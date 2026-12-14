package fr.stephan.mdosbox

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import fr.stephan.mdosbox.core.*
import fr.stephan.mdosbox.theme.FlatRoundTheme
import fr.stephan.mdosbox.theme.LocalFlatPalette
import fr.stephan.mdosbox.ui.FlatActionButton
import fr.stephan.mdosbox.ui.LibraryScreen
import fr.stephan.mdosbox.ui.SettingsScreen
import java.io.File

class MainActivity : ComponentActivity() {
    private lateinit var repo: LibraryRepository
    private lateinit var db: GameDatabase
    private var storageGrantedState = mutableStateOf(false)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        repo = LibraryRepository(this)
        db = GameDatabase.loadFromAssets(this)

        val initialSettings = repo.loadSettings()
        Localization.init(this, initialSettings.languageCode)
        storageGrantedState.value = hasAllFilesAccess()

        val initialGames = run {
            val loaded = repo.loadGames()
            if (initialSettings.autoScanDosFolder && storageGrantedState.value) {
                val scanned = repo.scanDosRoot(initialSettings.dosRootPath, loaded, db)
                if (scanned != loaded) repo.saveGames(scanned)
                scanned
            } else {
                loaded
            }
        }

        setContent {
            var settings by remember { mutableStateOf(initialSettings) }
            var games by remember { mutableStateOf(initialGames) }
            var selectedId by remember { mutableStateOf(initialGames.firstOrNull()?.id) }
            var filter by remember { mutableStateOf(LibraryFilter.ALL) }
            var searchQuery by remember { mutableStateOf("") }
            var showSettings by remember { mutableStateOf(false) }
            var showAddDialog by remember { mutableStateOf(false) }
            var bannerMessage by remember { mutableStateOf<String?>(null) }
            val hasPerm by storageGrantedState

            FlatRoundTheme(settings.theme) {
                if (showSettings) {
                    SettingsScreen(
                        settings = settings,
                        hasMt32Roms = repo.hasMt32Roms(),
                        soundfontCount = repo.listSoundfonts().size,
                        onUpdateSettings = { updated ->
                            settings = updated
                            repo.saveSettings(updated)
                        },
                        onBack = { showSettings = false }
                    )
                } else {
                    LibraryScreen(
                        games = games,
                        selectedId = selectedId,
                        filter = filter,
                        searchQuery = searchQuery,
                        settings = settings,
                        hasStoragePermission = hasPerm,
                        bannerMessage = bannerMessage,
                        onSelectGame = { id ->
                            selectedId = id
                            bannerMessage = null
                        },
                        onFilterChange = { filter = it },
                        onSearchChange = { searchQuery = it },
                        onLaunch = { game ->
                            val now = System.currentTimeMillis()
                            games = games.map { if (it.id == game.id) it.copy(lastPlayedAt = now) else it }
                            repo.saveGames(games)
                            startActivity(Intent(this, PlayActivity::class.java).putExtra(PlayActivity.EXTRA_GAME_ID, game.id))
                        },
                        onLaunchPrompt = {
                            startActivity(Intent(this, PlayActivity::class.java))
                        },
                        onAutoConfig = { game ->
                            val (configured, match) = db.applyAutoConfig(game, repo.hasMt32Roms())
                            games = games.map { if (it.id == game.id) configured else it }
                            repo.saveGames(games)
                            bannerMessage = when (match) {
                                is AutoConfigMatch.Exact -> {
                                    var m = Localization.t("autoconf.matched", match.entry.title, match.entry.year.toString())
                                    if (match.mt32Fallback) m += " · " + Localization.t("autoconf.mt32Fallback")
                                    m
                                }
                                is AutoConfigMatch.EngineFamily -> Localization.t("autoconf.engineFallback", match.name)
                                AutoConfigMatch.GenericBalanced -> Localization.t("autoconf.notFound")
                            }
                        },
                        onUpdateGame = { updated ->
                            games = games.map { if (it.id == updated.id) updated else it }
                            repo.saveGames(games)
                        },
                        onDeleteGame = { target ->
                            games = games.filterNot { it.id == target.id }
                            if (selectedId == target.id) selectedId = games.firstOrNull()?.id
                            repo.saveGames(games)
                        },
                        onRequestPermission = { requestAllFilesAccess() },
                        onRescan = {
                            File(settings.dosRootPath).mkdirs()
                            val scanned = repo.scanDosRoot(settings.dosRootPath, games, db)
                            games = scanned
                            if (selectedId == null) selectedId = scanned.firstOrNull()?.id
                            repo.saveGames(scanned)
                            bannerMessage = "${scanned.size} ${Localization.t("side.library").lowercase()}"
                        },
                        onOpenSettings = { showSettings = true },
                        onAddManual = { showAddDialog = true }
                    )
                }

                if (showAddDialog) {
                    AddGameManualDialog(
                        defaultRoot = settings.dosRootPath,
                        onDismiss = { showAddDialog = false },
                        onAdd = { pathInput ->
                            val f = File(pathInput.trim())
                            if (f.exists()) {
                                val exec = if (f.isDirectory) {
                                    DOSExecutableInspector.scanFolder(f).firstOrNull { it.format.isDosCompatible }?.relativePath ?: ""
                                } else ""
                                val base = GameProfile(title = f.nameWithoutExtension.ifBlank { f.name }, path = f.absolutePath, executable = exec)
                                val (configured, _) = db.applyAutoConfig(base, repo.hasMt32Roms())
                                games = listOf(configured) + games
                                selectedId = configured.id
                                repo.saveGames(games)
                                showAddDialog = false
                            } else {
                                bannerMessage = Localization.t("err.folderMissing", pathInput)
                                showAddDialog = false
                            }
                        }
                    )
                }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        storageGrantedState.value = hasAllFilesAccess()
    }

    private fun hasAllFilesAccess(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            true
        }
    }

    private fun requestAllFilesAccess() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                val intent = Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION).apply {
                    data = Uri.parse("package:$packageName")
                }
                startActivity(intent)
            } catch (_: Exception) {
                startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
            }
        }
    }
}

@Composable
private fun AddGameManualDialog(
    defaultRoot: String,
    onDismiss: () -> Unit,
    onAdd: (String) -> Unit
) {
    val p = LocalFlatPalette.current
    var path by remember { mutableStateOf("$defaultRoot/") }
    Dialog(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier
                .width(520.dp)
                .clip(RoundedCornerShape(22.dp))
                .background(p.main)
                .padding(22.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Text(Localization.t("add.title"), color = p.text, fontSize = 18.sp, fontWeight = FontWeight.Bold)
            Text(Localization.androidString("and.addHint"), color = p.textMuted, fontSize = 12.5.sp)
            OutlinedTextField(
                value = path,
                onValueChange = { path = it },
                singleLine = true,
                modifier = Modifier.fillMaxWidth()
            )
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                FlatActionButton(text = Localization.t("add.cancel"), onClick = onDismiss)
                Spacer(Modifier.width(8.dp))
                FlatActionButton(text = Localization.t("add.submit"), primary = true, onClick = { onAdd(path) })
            }
        }
    }
}
