package fr.stephan.mdosbox.ui

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import fr.stephan.mdosbox.core.AppSettings
import fr.stephan.mdosbox.core.AppThemeMode
import fr.stephan.mdosbox.core.AppUpdater
import fr.stephan.mdosbox.core.AudioLibraryManager
import fr.stephan.mdosbox.core.LibraryRepository
import fr.stephan.mdosbox.core.Localization
import fr.stephan.mdosbox.core.ReleaseUpdateInfo
import fr.stephan.mdosbox.core.SoundfontPack
import fr.stephan.mdosbox.core.UpdateCheckResult
import fr.stephan.mdosbox.theme.LocalFlatPalette
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
fun SettingsScreen(
    settings: AppSettings,
    repo: LibraryRepository,
    onUpdateSettings: (AppSettings) -> Unit,
    onBack: () -> Unit
) {
    val p = LocalFlatPalette.current
    val ctx = LocalContext.current
    val cfg = LocalConfiguration.current
    val scope = rememberCoroutineScope()
    val isLandscape = cfg.screenWidthDp >= 700 && cfg.screenWidthDp > cfg.screenHeightDp

    var refreshTick by remember { mutableIntStateOf(0) }
    var downloadingId by remember { mutableStateOf<String?>(null) }
    var downloadProgress by remember { mutableIntStateOf(0) }
    var downloadError by remember { mutableStateOf<String?>(null) }

    val hasMt32Roms = remember(refreshTick) { repo.hasMt32Roms() }
    val activeSf2 = remember(refreshTick, settings.defaultSoundfontName) {
        repo.selectedSoundfont(settings.defaultSoundfontName)?.name
    }

    fun startDownload(pack: SoundfontPack) {
        if (downloadingId != null) return
        downloadingId = pack.id
        downloadProgress = 0
        downloadError = null
        scope.launch {
            val res = withContext(Dispatchers.IO) {
                AudioLibraryManager.downloadPack(pack, repo.systemDir) { pct ->
                    downloadProgress = pct
                }
            }
            downloadingId = null
            if (res.isSuccess) {
                refreshTick++
                onUpdateSettings(settings.copy(defaultSoundfontName = pack.fileName))
            } else {
                downloadError = "${Localization.androidString("and.audio.dlError")} (${res.exceptionOrNull()?.message ?: ""})"
            }
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(p.bg)
            .statusBarsPadding()
            .navigationBarsPadding()
            .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(40.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            FlatActionButton(text = Localization.androidString("and.backLibrary"), onClick = onBack)
            BrandTitle(16)
            Text(
                "· ${Localization.t("settings.title")}",
                color = p.textMuted,
                fontSize = 14.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 1
            )
        }

        Column(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
                .verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            if (isLandscape) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                    verticalAlignment = Alignment.Top
                ) {
                    AppearanceAndLibraryCard(
                        modifier = Modifier.weight(1f),
                        settings = settings,
                        onUpdateSettings = onUpdateSettings
                    )
                    StylusAndAudioCard(
                        modifier = Modifier.weight(1f),
                        settings = settings,
                        repo = repo,
                        hasMt32Roms = hasMt32Roms,
                        activeSf2 = activeSf2,
                        refreshTick = refreshTick,
                        downloadingId = downloadingId,
                        downloadProgress = downloadProgress,
                        downloadError = downloadError,
                        onUpdateSettings = onUpdateSettings,
                        onSelectSoundfont = { fileName ->
                            onUpdateSettings(settings.copy(defaultSoundfontName = fileName))
                        },
                        onDownloadPack = ::startDownload
                    )
                }
            } else {
                AppearanceAndLibraryCard(
                    modifier = Modifier.fillMaxWidth(),
                    settings = settings,
                    onUpdateSettings = onUpdateSettings
                )
                StylusAndAudioCard(
                    modifier = Modifier.fillMaxWidth(),
                    settings = settings,
                    repo = repo,
                    hasMt32Roms = hasMt32Roms,
                    activeSf2 = activeSf2,
                    refreshTick = refreshTick,
                    downloadingId = downloadingId,
                    downloadProgress = downloadProgress,
                    downloadError = downloadError,
                    onUpdateSettings = onUpdateSettings,
                    onSelectSoundfont = { fileName ->
                        onUpdateSettings(settings.copy(defaultSoundfontName = fileName))
                    },
                    onDownloadPack = ::startDownload
                )
            }
            UpdatesCard(
                modifier = Modifier.fillMaxWidth(),
                settings = settings,
                onUpdateSettings = onUpdateSettings
            )
        }

        // Pied À propos & lien Soutenir (règle Socle)
        val appVer = remember { AppUpdater.currentVersion(ctx) }
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .background(p.card)
                .border(0.5.dp, p.borderSubtle, RoundedCornerShape(12.dp))
                .padding(horizontal = 14.dp, vertical = 10.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = "mDOSBOX Android $appVer · ${Localization.t("about.authors")} · ${Localization.t("about.license")}",
                color = p.textMuted,
                fontSize = 11.5.sp,
                modifier = Modifier.weight(1f),
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                text = "♥ ${Localization.t("about.support")}",
                color = p.text,
                fontSize = 12.sp,
                fontWeight = FontWeight.Medium,
                textDecoration = TextDecoration.Underline,
                maxLines = 1,
                softWrap = false,
                modifier = Modifier.clickable {
                    ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://github.com/sponsors/starbudweiser")))
                }
            )
        }
    }
}

@Composable
private fun AppearanceAndLibraryCard(
    modifier: Modifier,
    settings: AppSettings,
    onUpdateSettings: (AppSettings) -> Unit
) {
    val p = LocalFlatPalette.current
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .background(p.card)
            .border(0.5.dp, p.borderSubtle, RoundedCornerShape(12.dp))
    ) {
        SettingsCycleRow(
            title = Localization.t("settings.theme"),
            subtitle = "${Localization.t("settings.theme.dark")} / ${Localization.t("settings.theme.light")} / ${Localization.t("settings.theme.auto")}",
            value = when (settings.theme) {
                AppThemeMode.DARK -> Localization.t("settings.theme.dark")
                AppThemeMode.LIGHT -> Localization.t("settings.theme.light")
                AppThemeMode.AUTO -> Localization.t("settings.theme.auto")
            },
            onClick = {
                val vals = AppThemeMode.entries
                val next = vals[(vals.indexOf(settings.theme) + 1) % vals.size]
                onUpdateSettings(settings.copy(theme = next))
            }
        )
        HorizontalDivider(thickness = 0.5.dp, color = p.borderSubtle)
        SettingsCycleRow(
            title = Localization.t("settings.language"),
            subtitle = "FR · EN · ES · IT",
            value = when (settings.languageCode) {
                "fr" -> "Français"
                "en" -> "English"
                "es" -> "Español"
                "it" -> "Italiano"
                else -> Localization.t("settings.language.system")
            },
            onClick = {
                val langs = listOf("system", "fr", "en", "es", "it")
                val next = langs[(langs.indexOf(settings.languageCode).coerceAtLeast(0) + 1) % langs.size]
                Localization.setLanguagePreference(next)
                onUpdateSettings(settings.copy(languageCode = next))
            }
        )
        HorizontalDivider(thickness = 0.5.dp, color = p.borderSubtle)
        SettingsToggleRow(
            title = Localization.androidString("and.settings.autoscan"),
            subtitle = Localization.androidString("and.settings.autoscanSub"),
            checked = settings.autoScanDosFolder,
            onChecked = { onUpdateSettings(settings.copy(autoScanDosFolder = it)) }
        )
        HorizontalDivider(thickness = 0.5.dp, color = p.borderSubtle)
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            Text(Localization.androidString("and.dosFolder"), color = p.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
            Text(
                settings.dosRootPath,
                color = p.accentText,
                fontSize = 11.5.sp,
                fontFamily = FontFamily.Monospace,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

@Composable
private fun StylusAndAudioCard(
    modifier: Modifier,
    settings: AppSettings,
    repo: LibraryRepository,
    hasMt32Roms: Boolean,
    activeSf2: String?,
    refreshTick: Int,
    downloadingId: String?,
    downloadProgress: Int,
    downloadError: String?,
    onUpdateSettings: (AppSettings) -> Unit,
    onSelectSoundfont: (String) -> Unit,
    onDownloadPack: (SoundfontPack) -> Unit
) {
    val p = LocalFlatPalette.current
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .background(p.card)
            .border(0.5.dp, p.borderSubtle, RoundedCornerShape(12.dp))
    ) {
        SettingsToggleRow(
            title = Localization.androidString("and.settings.stylus"),
            subtitle = Localization.androidString("and.settings.stylusSub"),
            checked = settings.stylusHoverEnabled,
            onChecked = { onUpdateSettings(settings.copy(stylusHoverEnabled = it)) }
        )
        HorizontalDivider(thickness = 0.5.dp, color = p.borderSubtle)
        SettingsToggleRow(
            title = Localization.androidString("and.settings.stylusBtn"),
            subtitle = Localization.androidString("and.settings.stylusBtnSub"),
            checked = settings.stylusButtonRightClick,
            onChecked = { onUpdateSettings(settings.copy(stylusButtonRightClick = it)) }
        )
        HorizontalDivider(thickness = 0.5.dp, color = p.borderSubtle)
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Column(Modifier.weight(1f)) {
                Text(Localization.t("settings.audio.roms"), color = p.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                Text(
                    "MT32_CONTROL.ROM / MT32_PCM.ROM",
                    color = p.textMuted,
                    fontSize = 11.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            Text(
                text = if (hasMt32Roms) Localization.t("settings.engine.verified") else Localization.t("settings.audio.romsMissing"),
                color = if (hasMt32Roms) p.ok else p.warn,
                fontSize = 11.5.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                softWrap = false
            )
        }
        HorizontalDivider(thickness = 0.5.dp, color = p.borderSubtle)

        // Banques audio MIDI (.SF2) embarquées et téléchargeables
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Text(
                Localization.t("settings.audio.soundfonts"),
                color = p.text,
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold
            )
            if (downloadError != null) {
                Text(downloadError, color = p.danger, fontSize = 11.sp)
            }
            for (pack in AudioLibraryManager.catalog) {
                val installed = remember(refreshTick, pack.fileName) {
                    AudioLibraryManager.isInstalled(pack, repo.systemDir)
                }
                val isActive = installed && activeSf2.equals(pack.fileName, ignoreCase = true)
                val isDownloading = downloadingId == pack.id
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(9.dp))
                        .background(p.bg)
                        .padding(horizontal = 10.dp, vertical = 8.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(Modifier.weight(1f)) {
                        Text(
                            "${pack.title} · ${pack.sizeLabel}",
                            color = p.text,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.SemiBold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                        Text(
                            Localization.androidString(pack.descKey),
                            color = p.textMuted,
                            fontSize = 10.5.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                    when {
                        isDownloading -> {
                            Text(
                                "$downloadProgress %",
                                color = p.accentText,
                                fontSize = 11.5.sp,
                                fontWeight = FontWeight.SemiBold,
                                maxLines = 1
                            )
                        }
                        isActive -> {
                            Box(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(p.accent)
                                    .padding(horizontal = 10.dp, vertical = 5.dp)
                            ) {
                                Text(
                                    Localization.androidString("and.audio.active"),
                                    color = p.onAccent,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 1
                                )
                            }
                        }
                        installed -> {
                            Box(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(p.ctl)
                                    .clickable { onSelectSoundfont(pack.fileName) }
                                    .padding(horizontal = 10.dp, vertical = 5.dp)
                            ) {
                                Text(
                                    Localization.androidString("and.audio.use"),
                                    color = p.text,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Medium,
                                    maxLines = 1
                                )
                            }
                        }
                        else -> {
                            Box(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(p.ctl)
                                    .clickable(enabled = downloadingId == null) { onDownloadPack(pack) }
                                    .padding(horizontal = 10.dp, vertical = 5.dp)
                            ) {
                                Text(
                                    Localization.androidString("and.audio.download"),
                                    color = p.accentText,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 1
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun SettingsCycleRow(title: String, subtitle: String, value: String, onClick: () -> Unit) {
    val p = LocalFlatPalette.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 11.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, color = p.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
            Text(subtitle, color = p.textMuted, fontSize = 11.sp)
        }
        Text(
            "$value ▾",
            color = p.text,
            fontSize = 12.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 1,
            softWrap = false,
            modifier = Modifier
                .clip(RoundedCornerShape(8.dp))
                .background(p.ctl)
                .padding(horizontal = 10.dp, vertical = 5.dp)
        )
    }
}

@Composable
private fun SettingsToggleRow(title: String, subtitle: String, checked: Boolean, onChecked: (Boolean) -> Unit) {
    val p = LocalFlatPalette.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 14.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, color = p.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
            Text(subtitle, color = p.textMuted, fontSize = 11.sp)
        }
        Switch(
            checked = checked,
            onCheckedChange = onChecked,
            colors = SwitchDefaults.colors(
                checkedThumbColor = androidx.compose.ui.graphics.Color.White,
                checkedTrackColor = p.accent
            )
        )
    }
}

@Composable
private fun UpdatesCard(
    modifier: Modifier,
    settings: AppSettings,
    onUpdateSettings: (AppSettings) -> Unit
) {
    val p = LocalFlatPalette.current
    val ctx = LocalContext.current
    val currentVer = remember { AppUpdater.currentVersion(ctx) }
    var checking by remember { mutableStateOf(false) }
    var statusText by remember { mutableStateOf<String?>(null) }
    var available by remember { mutableStateOf<ReleaseUpdateInfo?>(null) }
    var downloadPct by remember { mutableStateOf<Int?>(null) }

    fun checkNow() {
        if (checking || downloadPct != null) return
        checking = true
        statusText = Localization.androidString("and.upd.checking")
        Thread {
            val res = AppUpdater.checkLatest(currentVer)
            AppUpdater.markChecked(ctx)
            (ctx as? android.app.Activity)?.runOnUiThread {
                checking = false
                when (res) {
                    is UpdateCheckResult.UpToDate -> {
                        available = null
                        statusText = Localization.androidString("and.upd.upToDate")
                    }
                    is UpdateCheckResult.Available -> {
                        available = res.info
                        statusText = String.format(Localization.androidString("and.upd.available"), res.info.version)
                    }
                    is UpdateCheckResult.Failed -> {
                        statusText = res.message
                    }
                }
            }
        }.start()
    }

    fun installNow(info: ReleaseUpdateInfo) {
        if (downloadPct != null) return
        downloadPct = 0
        AppUpdater.downloadAndPromptInstall(
            context = ctx,
            info = info,
            onProgress = { pct ->
                (ctx as? android.app.Activity)?.runOnUiThread {
                    downloadPct = pct
                }
            },
            onFinished = { ok, err ->
                (ctx as? android.app.Activity)?.runOnUiThread {
                    downloadPct = null
                    if (!ok) {
                        statusText = if (err == "perm") {
                            Localization.androidString("and.upd.permNeeded")
                        } else {
                            err
                        }
                    }
                }
            }
        )
    }

    Column(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .background(p.card)
            .border(0.5.dp, p.borderSubtle, RoundedCornerShape(12.dp))
    ) {
        SettingsToggleRow(
            title = Localization.androidString("and.upd.auto"),
            subtitle = Localization.androidString("and.upd.autoSub"),
            checked = settings.autoCheckUpdates,
            onChecked = { onUpdateSettings(settings.copy(autoCheckUpdates = it)) }
        )
        HorizontalDivider(thickness = 0.5.dp, color = p.borderSubtle)
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 11.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Column(Modifier.weight(1f)) {
                Text(
                    Localization.androidString("and.upd.title"),
                    color = p.text,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold
                )
                val sub = when {
                    downloadPct != null -> String.format(Localization.androidString("and.upd.downloading"), downloadPct)
                    statusText != null -> statusText!!
                    else -> String.format(Localization.androidString("and.upd.current"), currentVer)
                }
                Text(sub, color = p.textMuted, fontSize = 11.sp)
            }
            val avail = available
            if (avail != null) {
                FlatActionButton(
                    text = String.format(Localization.androidString("and.upd.install"), avail.version),
                    primary = true,
                    onClick = { installNow(avail) }
                )
            } else {
                FlatActionButton(
                    text = Localization.androidString("and.upd.check"),
                    onClick = ::checkNow
                )
            }
        }
    }
}
