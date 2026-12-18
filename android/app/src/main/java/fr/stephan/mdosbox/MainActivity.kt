package fr.stephan.mdosbox

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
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
import fr.stephan.mdosbox.ui.SplashOverlay
import java.io.File

class MainActivity : ComponentActivity() {
    private lateinit var repo: LibraryRepository
    private lateinit var db: GameDatabase
    private var storageGrantedState = mutableStateOf(false)
    private var onFolderPickedCallback: ((String) -> Unit)? = null

    private val folderPickerLauncher = registerForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri ->
        if (uri != null) {
            val resolved = resolveTreeUriToPath(uri)
            if (resolved != null) {
                onFolderPickedCallback?.invoke(resolved)
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        repo = LibraryRepository(this)
        repo.ensureBundledSoundfont()
        db = GameDatabase.loadFromAssets(this)

        val initialSettings = repo.loadSettings()
        Localization.init(this, initialSettings.languageCode)
        storageGrantedState.value = hasAllFilesAccess()

        val initialGames = repo.loadGames()

        setContent {
            var settings by remember { mutableStateOf(initialSettings) }
            var games by remember { mutableStateOf(initialGames) }
            var selectedId by remember { mutableStateOf(initialGames.firstOrNull()?.id) }
            var filter by remember { mutableStateOf(LibraryFilter.ALL) }
            var searchQuery by remember { mutableStateOf("") }
            var showSettings by remember { mutableStateOf(false) }
            var showAddDialog by remember { mutableStateOf(false) }
            var bannerMessage by remember { mutableStateOf<String?>(null) }
            var isScanning by remember { mutableStateOf(false) }
            var scanStatusText by remember { mutableStateOf<String?>(null) }
            val hasPerm by storageGrantedState
            var showSplash by rememberSaveable { mutableStateOf(true) }

            fun startScan(targetPath: String, silentIfNone: Boolean = false) {
                if (isScanning) return
                isScanning = true
                scanStatusText = Localization.androidString("and.scanning.start")
                bannerMessage = null
                val snapshot = games.toList()
                Thread {
                    File(targetPath).mkdirs()
                    var addedCount = 0
                    val gone = repo.missingGames(targetPath, snapshot).map { it.id }.toSet()
                    if (gone.isNotEmpty()) {
                        runOnUiThread {
                            val next = games.filterNot { it.id in gone }
                            games = next
                            if (selectedId in gone) selectedId = next.firstOrNull()?.id
                            repo.saveGames(next)
                        }
                    }
                    repo.scanDosRootProgressive(
                        rootPath = targetPath,
                        existing = snapshot,
                        db = db,
                        onProgress = { itemName ->
                            runOnUiThread {
                                scanStatusText = String.format(Localization.androidString("and.scanning.item"), itemName)
                            }
                        },
                        onGameFound = { newGame ->
                            addedCount += 1
                            runOnUiThread {
                                if (games.none { it.path == newGame.path }) {
                                    val next = games + newGame
                                    games = next
                                    if (selectedId == null) selectedId = newGame.id
                                    repo.saveGames(next)
                                }
                            }
                        }
                    )
                    runOnUiThread {
                        isScanning = false
                        scanStatusText = null
                        val parts = buildList {
                            if (addedCount > 0) add(Localization.t("scan.result", addedCount))
                            if (gone.isNotEmpty()) add(Localization.t("scan.removed", gone.size))
                        }
                        if (parts.isNotEmpty()) {
                            bannerMessage = parts.joinToString(" · ")
                        } else if (!silentIfNone) {
                            bannerMessage = Localization.t("scan.none")
                        }
                    }
                }.start()
            }

            LaunchedEffect(hasPerm) {
                if (settings.autoScanDosFolder && hasPerm && !isScanning) {
                    startScan(settings.dosRootPath, silentIfNone = true)
                }
            }

            LaunchedEffect(Unit) {
                if (settings.autoCheckUpdates && AppUpdater.shouldAutoCheck(this@MainActivity)) {
                    Thread {
                        val cur = AppUpdater.currentVersion(this@MainActivity)
                        val res = AppUpdater.checkLatest(cur)
                        AppUpdater.markChecked(this@MainActivity)
                        if (res is UpdateCheckResult.Available) {
                            runOnUiThread {
                                bannerMessage = String.format(
                                    Localization.androidString("and.upd.available"),
                                    res.info.version
                                )
                            }
                        }
                    }.start()
                }
            }

            FlatRoundTheme(settings.theme) {
              Box(Modifier.fillMaxSize()) {
               Box(Modifier.fillMaxSize().blur(if (launching) 3.dp else 0.dp)) {
                if (showSettings) {
                    SettingsScreen(
                        settings = settings,
                        repo = repo,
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
                        isScanning = isScanning,
                        scanStatusText = scanStatusText,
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
                            launchPlay(Intent(this@MainActivity, PlayActivity::class.java).putExtra(PlayActivity.EXTRA_GAME_ID, game.id))
                        },
                        onLaunchPrompt = {
                            launchPlay(Intent(this@MainActivity, PlayActivity::class.java))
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
                            startScan(settings.dosRootPath, silentIfNone = false)
                        },
                        onPickAndScanFolder = {
                            onFolderPickedCallback = { chosenPath ->
                                val updatedSettings = settings.copy(dosRootPath = chosenPath)
                                settings = updatedSettings
                                repo.saveSettings(updatedSettings)
                                startScan(chosenPath, silentIfNone = false)
                            }
                            folderPickerLauncher.launch(null)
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
                if (showSplash) SplashOverlay { showSplash = false }
               }
               if (launching) Box(Modifier.fillMaxSize().background(Color(0x33131316)))
              }
            }
        }
    }

    private var launching by mutableStateOf(false)

    /** Floute la bibliothèque, puis lance le jeu une fois le flou dessiné. */
    private fun launchPlay(intent: Intent) {
        launching = true
        window.decorView.postDelayed({ startActivity(intent) }, 150)
    }

    override fun onResume() {
        super.onResume()
        launching = false
        storageGrantedState.value = hasAllFilesAccess()
    }

    private fun resolveTreeUriToPath(treeUri: Uri): String? {
        return try {
            val docId = DocumentsContract.getTreeDocumentId(treeUri)
            val parts = docId.split(":")
            if (parts.size >= 2 && parts[0].equals("primary", ignoreCase = true)) {
                val rel = parts[1].trimStart('/')
                if (rel.isEmpty()) "/storage/emulated/0" else "/storage/emulated/0/$rel"
            } else if (parts.size >= 2) {
                "/storage/${parts[0]}/${parts[1]}"
            } else {
                null
            }
        } catch (_: Exception) {
            null
        }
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
