package fr.stephan.mdosbox.ui

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.VolumeUp
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import fr.stephan.mdosbox.R
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import fr.stephan.mdosbox.core.*
import fr.stephan.mdosbox.theme.LocalFlatPalette
import fr.stephan.mdosbox.theme.pastelPair

@Composable
fun BrandTitle(size: Int = 16) {
    val p = LocalFlatPalette.current
    Text(
        text = buildAnnotatedString {
            withStyle(SpanStyle(color = p.brandM, fontWeight = FontWeight.Bold)) { append("m") }
            withStyle(SpanStyle(color = p.text, fontWeight = FontWeight.Bold)) { append("DOSBOX") }
        },
        fontSize = size.sp,
        letterSpacing = 0.3.sp,
        maxLines = 1
    )
}

@Composable
fun LibraryScreen(
    games: List<GameProfile>,
    selectedId: String?,
    filter: LibraryFilter,
    searchQuery: String,
    settings: AppSettings,
    hasStoragePermission: Boolean,
    bannerMessage: String?,
    isScanning: Boolean = false,
    scanStatusText: String? = null,
    onSelectGame: (String) -> Unit,
    onFilterChange: (LibraryFilter) -> Unit,
    onSearchChange: (String) -> Unit,
    onLaunch: (GameProfile) -> Unit,
    onLaunchPrompt: () -> Unit,
    onAutoConfig: (GameProfile) -> Unit,
    onUpdateGame: (GameProfile) -> Unit,
    onDeleteGame: (GameProfile) -> Unit,
    onRequestPermission: () -> Unit,
    onRescan: () -> Unit,
    onPickAndScanFolder: () -> Unit,
    onOpenSettings: () -> Unit,
    onAddManual: () -> Unit
) {
    val p = LocalFlatPalette.current
    val config = LocalConfiguration.current
    val isLandscape = config.screenWidthDp >= 600 && config.screenHeightDp >= 540 && config.screenWidthDp >= config.screenHeightDp
    val narrow = config.screenWidthDp < 480

    val filtered = remember(games, filter, searchQuery) {
        val q = searchQuery.trim().lowercase()
        games.filter { g ->
            val okFilter = when (filter) {
                LibraryFilter.ALL -> true
                LibraryFilter.FAVORITES -> g.isFavorite
                LibraryFilter.RECENT -> g.lastPlayedAt != null
                LibraryFilter.MT32 -> g.midiSynth == MidiSynth.MT32
            }
            val okSearch = q.isEmpty() || "${g.title} ${g.genre} ${g.studio}".lowercase().contains(q)
            okFilter && okSearch
        }
    }
    val selectedGame = filtered.firstOrNull { it.id == selectedId } ?: filtered.firstOrNull()

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(p.bg)
            .statusBarsPadding()
            .navigationBarsPadding()
    ) {
        // Barre haute compacte (44 dp)
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(44.dp)
                .padding(horizontal = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            BrandTitle(16)
            if (!narrow) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                Box(Modifier.size(7.dp).clip(CircleShape).background(p.ok))
                Text(
                    text = if (isLandscape) Localization.androidString("and.stylus.ready")
                    else "ARM64 · ${games.size} jeux",
                    color = p.textMuted,
                    fontSize = 12.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            }
            Spacer(Modifier.weight(1f))
            if (isLandscape) {
                FlatActionButton(
                    text = Localization.t("titlebar.prompt"),
                    onClick = onLaunchPrompt
                )
            }
            if (narrow) {
                FlatIconSquareButton(
                    icon = Icons.Rounded.FolderOpen,
                    contentDesc = Localization.androidString("and.scanFolder"),
                    onClick = { if (!isScanning) onPickAndScanFolder() }
                )
                FlatIconSquareButton(
                    icon = Icons.Rounded.Add,
                    contentDesc = Localization.t("titlebar.add"),
                    onClick = onAddManual
                )
            } else {
                FlatActionButton(
                    text = if (isScanning) Localization.androidString("and.scanning.start") else Localization.androidString("and.scanFolder"),
                    onClick = { if (!isScanning) onPickAndScanFolder() }
                )
                FlatActionButton(
                    text = "+ ${Localization.t("titlebar.add")}",
                    onClick = onAddManual
                )
            }
            FlatIconSquareButton(
                icon = Icons.Rounded.Tune,
                contentDesc = Localization.t("titlebar.settings"),
                onClick = onOpenSettings
            )
        }

        if (isScanning) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 14.dp, vertical = 4.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .background(p.panel)
                    .border(0.8.dp, p.accent.copy(alpha = 0.45f), RoundedCornerShape(10.dp))
                    .padding(horizontal = 12.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                CircularProgressIndicator(
                    modifier = Modifier.size(16.dp),
                    strokeWidth = 2.dp,
                    color = p.accent
                )
                Text(
                    text = scanStatusText ?: Localization.androidString("and.scanning.start"),
                    color = p.text,
                    fontSize = 12.5.sp,
                    fontWeight = FontWeight.Medium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f)
                )
                Text(
                    text = "${games.size}",
                    color = p.accent,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold
                )
            }
        }

        if (isLandscape) {
            // Paysage sur grand écran : 2 colonnes
            Row(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(start = 8.dp, end = 8.dp, bottom = 8.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                SidebarPane(
                    modifier = Modifier.width(268.dp).fillMaxHeight(),
                    games = games,
                    filtered = filtered,
                    selectedId = selectedGame?.id,
                    filter = filter,
                    searchQuery = searchQuery,
                    dosRoot = settings.dosRootPath,
                    hasStoragePermission = hasStoragePermission,
                    onSelectGame = onSelectGame,
                    onFilterChange = onFilterChange,
                    onSearchChange = onSearchChange,
                    onRequestPermission = onRequestPermission,
                    onRescan = onRescan,
                    onPickAndScanFolder = onPickAndScanFolder
                )
                MainDetailPane(
                    modifier = Modifier.weight(1f).fillMaxHeight(),
                    game = selectedGame,
                    bannerMessage = bannerMessage,
                    hasStoragePermission = hasStoragePermission,
                    onLaunch = onLaunch,
                    onAutoConfig = onAutoConfig,
                    onUpdateGame = onUpdateGame,
                    onDeleteGame = onDeleteGame,
                    onLaunchPrompt = onLaunchPrompt,
                    onRequestPermission = onRequestPermission,
                    onRescan = onRescan,
                    onPickAndScanFolder = onPickAndScanFolder
                )
            }
        } else {
            // Mode Carnet (Portrait — Écran 3 de la maquette)
            PortraitLibraryPane(
                games = games,
                filtered = filtered,
                filter = filter,
                searchQuery = searchQuery,
                hasStoragePermission = hasStoragePermission,
                bannerMessage = bannerMessage,
                onFilterChange = onFilterChange,
                onSearchChange = onSearchChange,
                onLaunch = onLaunch,
                onAutoConfig = onAutoConfig,
                onRequestPermission = onRequestPermission,
                onRescan = onRescan,
                onPickAndScanFolder = onPickAndScanFolder
            )
        }
    }
}

@Composable
private fun SidebarPane(
    modifier: Modifier,
    games: List<GameProfile>,
    filtered: List<GameProfile>,
    selectedId: String?,
    filter: LibraryFilter,
    searchQuery: String,
    dosRoot: String,
    hasStoragePermission: Boolean,
    onSelectGame: (String) -> Unit,
    onFilterChange: (LibraryFilter) -> Unit,
    onSearchChange: (String) -> Unit,
    onRequestPermission: () -> Unit,
    onRescan: () -> Unit,
    onPickAndScanFolder: () -> Unit
) {
    val p = LocalFlatPalette.current
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .background(p.panel)
            .border(0.5.dp, p.border, RoundedCornerShape(12.dp))
            .padding(10.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Image(
            painter = painterResource(R.drawable.mdosbox_logo),
            contentDescription = null,
            contentScale = ContentScale.Fit,
            modifier = Modifier.fillMaxWidth().height(64.dp)
        )
        Box(Modifier.fillMaxWidth().height(0.5.dp).background(p.border))

        SearchPill(searchQuery, onSearchChange)

        // Grille 2x2 symétrique des filtres
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                FilterPill(
                    modifier = Modifier.weight(1f),
                    label = Localization.t("side.filter.all"),
                    count = games.size,
                    active = filter == LibraryFilter.ALL,
                    onClick = { onFilterChange(LibraryFilter.ALL) }
                )
                FilterPill(
                    modifier = Modifier.weight(1f),
                    label = Localization.t("side.filter.fav"),
                    count = games.count { it.isFavorite },
                    active = filter == LibraryFilter.FAVORITES,
                    onClick = { onFilterChange(LibraryFilter.FAVORITES) }
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                FilterPill(
                    modifier = Modifier.weight(1f),
                    label = Localization.t("side.filter.recent"),
                    count = games.count { it.lastPlayedAt != null },
                    active = filter == LibraryFilter.RECENT,
                    onClick = { onFilterChange(LibraryFilter.RECENT) }
                )
                FilterPill(
                    modifier = Modifier.weight(1f),
                    label = Localization.t("side.filter.mt32"),
                    count = games.count { it.midiSynth == MidiSynth.MT32 },
                    active = filter == LibraryFilter.MT32,
                    onClick = { onFilterChange(LibraryFilter.MT32) }
                )
            }
        }

        if (filtered.isEmpty()) {
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(11.dp))
                    .border(0.5.dp, p.border, RoundedCornerShape(11.dp))
                    .padding(16.dp),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = Localization.t("side.empty.desc"),
                    color = p.textMuted,
                    fontSize = 12.sp,
                    textAlign = TextAlign.Center
                )
            }
        } else {
            LazyColumn(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(3.dp)
            ) {
                items(filtered, key = { it.id }) { game ->
                    val isSel = game.id == selectedId
                    val (tBg, tFg) = pastelPair(game.color)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(11.dp))
                            .background(if (isSel) p.selected else p.panel.copy(alpha = 0f))
                            .clickable { onSelectGame(game.id) }
                            .padding(horizontal = 8.dp, vertical = 7.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Box(
                            modifier = Modifier
                                .size(36.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .background(tBg),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(game.monogram, color = tFg, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                        }
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = game.title,
                                color = p.text,
                                fontSize = 12.5.sp,
                                fontWeight = FontWeight.SemiBold,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            Text(
                                text = "${game.year} · ${game.genre}",
                                color = p.textMuted,
                                fontSize = 11.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                        Text(
                            text = game.audioBadge,
                            color = p.accentText,
                            fontSize = 10.5.sp,
                            fontWeight = FontWeight.SemiBold,
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(p.ctl)
                                .padding(horizontal = 8.dp, vertical = 2.dp)
                        )
                    }
                }
            }
        }

        // Encart résumé centré en bas (règle Socle)
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(11.dp))
                .background(p.cardAlt)
                .border(0.5.dp, p.borderSubtle, RoundedCornerShape(11.dp))
                .padding(horizontal = 12.dp, vertical = 10.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Text(
                Localization.androidString("and.storage.title"),
                color = p.text,
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold
            )
            Text(
                text = dosRoot.replace("/storage/emulated/0", "/sdcard"),
                color = p.accentText,
                fontSize = 11.sp,
                fontFamily = FontFamily.Monospace,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            FlatActionButton(
                text = if (hasStoragePermission) Localization.androidString("and.storage.rescan")
                else Localization.androidString("and.storage.perm"),
                primary = !hasStoragePermission,
                modifier = Modifier.fillMaxWidth().padding(top = 4.dp),
                onClick = if (hasStoragePermission) onRescan else onRequestPermission
            )
            if (hasStoragePermission) {
                FlatActionButton(
                    text = Localization.androidString("and.scanFolder"),
                    modifier = Modifier.fillMaxWidth().padding(top = 2.dp),
                    onClick = onPickAndScanFolder
                )
            }
        }
    }
}

@Composable
private fun MainDetailPane(
    modifier: Modifier,
    game: GameProfile?,
    bannerMessage: String?,
    hasStoragePermission: Boolean,
    onLaunch: (GameProfile) -> Unit,
    onAutoConfig: (GameProfile) -> Unit,
    onUpdateGame: (GameProfile) -> Unit,
    onDeleteGame: (GameProfile) -> Unit,
    onLaunchPrompt: () -> Unit,
    onRequestPermission: () -> Unit,
    onRescan: () -> Unit,
    onPickAndScanFolder: () -> Unit
) {
    val p = LocalFlatPalette.current
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .background(p.main)
            .border(0.5.dp, p.border, RoundedCornerShape(12.dp))
            .padding(horizontal = 14.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        if (game == null) {
            // État vide centré
            Column(
                modifier = Modifier.fillMaxSize().padding(24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center
            ) {
                Box(
                    modifier = Modifier
                        .size(72.dp)
                        .clip(RoundedCornerShape(18.dp))
                        .background(p.brandM),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(Icons.Rounded.Terminal, null, tint = androidx.compose.ui.graphics.Color.White, modifier = Modifier.size(36.dp))
                }
                Spacer(Modifier.height(12.dp))
                BrandTitle(22)
                Spacer(Modifier.height(8.dp))
                Text(
                    text = Localization.androidString("and.addHint"),
                    color = p.textMuted,
                    fontSize = 13.sp,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.widthIn(max = 420.dp)
                )
                Spacer(Modifier.height(14.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    FlatActionButton(
                        text = if (hasStoragePermission) Localization.androidString("and.storage.rescan")
                        else Localization.androidString("and.storage.perm"),
                        primary = true,
                        large = true,
                        onClick = if (hasStoragePermission) onRescan else onRequestPermission
                    )
                    FlatActionButton(
                        text = Localization.t("welcome.openPrompt"),
                        large = true,
                        onClick = onLaunchPrompt
                    )
                }
            }
            return
        }

        val (tBg, tFg) = pastelPair(game.color)

        // Hero fiche jeu
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .background(p.card)
                .border(0.5.dp, p.borderSubtle, RoundedCornerShape(12.dp))
                .padding(horizontal = 14.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Box(
                modifier = Modifier
                    .size(48.dp)
                    .clip(RoundedCornerShape(13.dp))
                    .background(tBg),
                contentAlignment = Alignment.Center
            ) {
                Text(game.monogram, color = tFg, fontSize = 16.sp, fontWeight = FontWeight.ExtraBold)
            }
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    game.title,
                    color = p.text,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    text = buildString {
                        if (game.studio.isNotBlank()) append("${game.studio} · ")
                        append("${game.year} · ")
                        append(game.path.replace("/storage/emulated/0", "/sdcard"))
                    },
                    color = p.textMuted,
                    fontSize = 11.5.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                FlatActionButton(
                    text = "▶ ${Localization.t("hero.launch")}",
                    primary = true,
                    large = true,
                    onClick = { onLaunch(game) }
                )
                FlatActionButton(
                    text = "✦ ${Localization.t("hero.autoConfig")}",
                    large = true,
                    onClick = { onAutoConfig(game) }
                )
                FlatIconSquareButton(
                    icon = if (game.isFavorite) Icons.Rounded.Star else Icons.Rounded.StarOutline,
                    contentDesc = Localization.t("side.filter.fav"),
                    size = 36,
                    onClick = { onUpdateGame(game.copy(isFavorite = !game.isFavorite)) }
                )
                FlatIconSquareButton(
                    icon = Icons.Rounded.DeleteOutline,
                    contentDesc = Localization.t("media.delete"),
                    size = 36,
                    onClick = { onDeleteGame(game) }
                )
            }
        }

        if (!bannerMessage.isNullOrBlank()) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(9.dp))
                    .background(p.card)
                    .border(0.5.dp, p.borderSubtle, RoundedCornerShape(9.dp))
                    .padding(horizontal = 12.dp, vertical = 7.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Icon(Icons.Rounded.AutoFixHigh, null, tint = p.ok, modifier = Modifier.size(16.dp))
                Text(bannerMessage, color = p.text, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }

        // Grille 2x2 de 4 cartes matérielles (hauteurs égales, zéro vide)
        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Row(
                modifier = Modifier.weight(1f),
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                HardwareCard(
                    modifier = Modifier.weight(1f).fillMaxHeight(),
                    title = "${Localization.t("card.video.title")} (GLES3)",
                    subtitle = displaySummary(),
                    icon = Icons.Rounded.Monitor,
                    color = PastelColor.CYAN
                ) {
                    KvCycleRow(
                        label = Localization.t("card.video.shader"),
                        value = Localization.t(game.shader.locKey),
                        onClick = {
                            val vals = ShaderMode.entries
                            val next = vals[(vals.indexOf(game.shader) + 1) % vals.size]
                            onUpdateGame(game.copy(shader = next))
                        }
                    )
                    KvCycleRow(
                        label = Localization.t("card.video.aspect"),
                        value = if (game.aspect43) Localization.t("aspect.authentic") else Localization.t("aspect.stretch"),
                        onClick = { onUpdateGame(game.copy(aspect43 = !game.aspect43)) }
                    )
                    KvTextRow(Localization.androidString("and.orientation"), Localization.androidString("and.landscape"))
                }

                HardwareCard(
                    modifier = Modifier.weight(1f).fillMaxHeight(),
                    title = Localization.t("card.audio.title"),
                    subtitle = "AAudio · 48 kHz",
                    icon = Icons.AutoMirrored.Rounded.VolumeUp,
                    color = PastelColor.LAV
                ) {
                    KvCycleRow(
                        label = Localization.t("card.audio.soundcard"),
                        value = Localization.t(game.soundCard.locKey),
                        onClick = {
                            val vals = SoundCard.entries
                            val next = vals[(vals.indexOf(game.soundCard) + 1) % vals.size]
                            onUpdateGame(game.copy(soundCard = next))
                        }
                    )
                    KvCycleRow(
                        label = Localization.t("card.audio.midi"),
                        value = Localization.t(game.midiSynth.locKey),
                        onClick = {
                            val vals = MidiSynth.entries
                            val next = vals[(vals.indexOf(game.midiSynth) + 1) % vals.size]
                            onUpdateGame(game.copy(midiSynth = next))
                        }
                    )
                    KvTextRow(Localization.t("card.audio.volume"), "${game.volume} %")
                }
            }

            Row(
                modifier = Modifier.weight(1f),
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                HardwareCard(
                    modifier = Modifier.weight(1f).fillMaxHeight(),
                    title = Localization.t("card.cpu.title"),
                    subtitle = "Helio G99 · ARM64",
                    icon = Icons.Rounded.Memory,
                    color = PastelColor.PEACH
                ) {
                    KvCycleRow(
                        label = Localization.t("card.cpu.arch"),
                        value = Localization.t(game.cpuArch.locKey),
                        onClick = {
                            val vals = CPUArch.entries
                            val next = vals[(vals.indexOf(game.cpuArch) + 1) % vals.size]
                            onUpdateGame(game.copy(cpuArch = next))
                        }
                    )
                    KvCycleRow(
                        label = Localization.t("card.cpu.cycles"),
                        value = game.cyclesDisplay,
                        onClick = {
                            val opts = listOf("auto", "3000", "6000", "12000", "20000", "max")
                            val idx = opts.indexOf(game.cpuCycles.lowercase())
                            val next = opts[(idx + 1) % opts.size]
                            onUpdateGame(game.copy(cpuCycles = next))
                        }
                    )
                    KvCycleRow(
                        label = Localization.t("card.cpu.ram"),
                        value = game.ramDisplay,
                        onClick = {
                            val opts = listOf(4, 8, 16, 32, 64)
                            val next = opts[(opts.indexOf(game.ramMB).coerceAtLeast(0) + 1) % opts.size]
                            onUpdateGame(game.copy(ramMB = next))
                        }
                    )
                }

                HardwareCard(
                    modifier = Modifier.weight(1f).fillMaxHeight(),
                    title = Localization.androidString("and.card.input"),
                    subtitle = Localization.androidString("and.card.inputSub"),
                    icon = Icons.Rounded.Edit,
                    color = PastelColor.MINT
                ) {
                    KvCycleRow(
                        label = Localization.androidString("and.inputMode"),
                        value = when (game.inputMode) {
                            InputControlMode.STYLUS_DIRECT -> Localization.androidString("and.stylus.mode.direct")
                            InputControlMode.TOUCH_RELATIVE -> Localization.androidString("and.stylus.mode.touch")
                            InputControlMode.GAMEPAD -> Localization.androidString("and.stylus.mode.pad")
                        },
                        onClick = {
                            val vals = InputControlMode.entries
                            val next = vals[(vals.indexOf(game.inputMode) + 1) % vals.size]
                            onUpdateGame(game.copy(inputMode = next))
                        }
                    )
                    ExecutableRow(game) { onUpdateGame(game.copy(executable = it)) }
                    KvMonoRow(
                        Localization.t("card.drive.args"),
                        game.arguments.ifBlank { Localization.t("card.drive.argsNone") }
                    )
                }
            }
        }

        // Pied de fiche (Docteur DOS)
        // Diagnostic lancé hors du fil principal (lecture de fichiers), affiché dès qu'il est prêt.
        val doctorReport by produceState<DOSDoctorReport?>(null, game.id, game.path, game.executable, game.midiSynth) {
            value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                DOSDoctor.diagnoseAndPrepare(
                    gameFolder = java.io.File(game.path),
                    executable = game.executable,
                    midiAvailable = game.midiSynth != MidiSynth.NONE,
                    profilesDir = java.io.File(game.path),
                    gameId = game.id,
                    dryRun = true
                )
            }
        }
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .background(p.card)
                .border(0.5.dp, p.borderSubtle, RoundedCornerShape(12.dp))
                .padding(horizontal = 12.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Box(Modifier.size(7.dp).clip(CircleShape).background(p.ok))
            Text(
                text = if (doctorReport?.hasFixes == true) {
                    "${Localization.androidString("and.doctor")} : ${doctorReport?.summary} · ${Localization.androidString("and.stylus.hint")}"
                } else {
                    Localization.androidString("and.stylus.hint")
                },
                color = p.textMuted,
                fontSize = 11.5.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f)
            )
        }
    }
}

@Composable
private fun PortraitLibraryPane(
    games: List<GameProfile>,
    filtered: List<GameProfile>,
    filter: LibraryFilter,
    searchQuery: String,
    hasStoragePermission: Boolean,
    bannerMessage: String?,
    onFilterChange: (LibraryFilter) -> Unit,
    onSearchChange: (String) -> Unit,
    onLaunch: (GameProfile) -> Unit,
    onAutoConfig: (GameProfile) -> Unit,
    onRequestPermission: () -> Unit,
    onRescan: () -> Unit,
    onPickAndScanFolder: () -> Unit
) {
    val p = LocalFlatPalette.current
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 10.dp, vertical = 6.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        SearchPill(searchQuery, onSearchChange)
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            FilterPill(Modifier.weight(1f), Localization.t("side.filter.all"), games.size, filter == LibraryFilter.ALL) { onFilterChange(LibraryFilter.ALL) }
            FilterPill(Modifier.weight(1f), Localization.t("side.filter.fav"), games.count { it.isFavorite }, filter == LibraryFilter.FAVORITES) { onFilterChange(LibraryFilter.FAVORITES) }
            FilterPill(Modifier.weight(1f), Localization.t("side.filter.recent"), games.count { it.lastPlayedAt != null }, filter == LibraryFilter.RECENT) { onFilterChange(LibraryFilter.RECENT) }
            FilterPill(Modifier.weight(1f), Localization.t("side.filter.mt32"), games.count { it.midiSynth == MidiSynth.MT32 }, filter == LibraryFilter.MT32) { onFilterChange(LibraryFilter.MT32) }
        }

        if (!bannerMessage.isNullOrBlank()) {
            Text(bannerMessage, color = p.ok, fontSize = 12.sp, modifier = Modifier.padding(horizontal = 4.dp))
        }

        if (filtered.isEmpty()) {
            Column(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(13.dp))
                    .background(p.card)
                    .padding(24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center
            ) {
                Text(Localization.androidString("and.addHint"), color = p.textMuted, textAlign = TextAlign.Center)
                Spacer(Modifier.height(12.dp))
                FlatActionButton(
                    text = if (hasStoragePermission) Localization.androidString("and.storage.rescan")
                    else Localization.androidString("and.storage.perm"),
                    primary = true,
                    large = true,
                    onClick = if (hasStoragePermission) onRescan else onRequestPermission
                )
            }
        } else {
            LazyColumn(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                items(filtered, key = { it.id }) { game ->
                    val (tBg, tFg) = pastelPair(game.color)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(13.dp))
                            .background(p.card)
                            .border(0.5.dp, p.borderSubtle, RoundedCornerShape(13.dp))
                            .padding(horizontal = 14.dp, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        Box(
                            modifier = Modifier.size(44.dp).clip(RoundedCornerShape(11.dp)).background(tBg),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(game.monogram, color = tFg, fontSize = 14.sp, fontWeight = FontWeight.Bold)
                        }
                        Column(modifier = Modifier.weight(1f)) {
                            Text(game.title, color = p.text, fontSize = 14.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text("${game.year} · ${game.genre} · ${game.audioBadge}", color = p.textMuted, fontSize = 11.5.sp, maxLines = 1)
                        }
                        FlatActionButton(text = "✦", onClick = { onAutoConfig(game) })
                        FlatActionButton(text = "▶ ${Localization.t("hero.launch")}", primary = true, onClick = { onLaunch(game) })
                    }
                }
            }
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .background(p.cardAlt)
                .border(0.5.dp, p.borderSubtle, RoundedCornerShape(12.dp))
                .padding(12.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Text(Localization.androidString("and.stylus.ready"), color = p.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
            Text(Localization.androidString("and.addHint"), color = p.textMuted, fontSize = 11.sp, textAlign = TextAlign.Center)
        }
    }
}

@Composable
private fun HardwareCard(
    modifier: Modifier,
    title: String,
    subtitle: String,
    icon: ImageVector,
    color: PastelColor,
    content: @Composable ColumnScope.() -> Unit
) {
    val p = LocalFlatPalette.current
    val (bg, fg) = pastelPair(color)
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .background(p.card)
            .border(0.5.dp, p.borderSubtle, RoundedCornerShape(12.dp))
            .padding(horizontal = 14.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.SpaceBetween
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(9.dp)) {
            Box(
                modifier = Modifier.size(28.dp).clip(RoundedCornerShape(8.dp)).background(bg),
                contentAlignment = Alignment.Center
            ) {
                Icon(icon, null, tint = fg, modifier = Modifier.size(16.dp))
            }
            Column {
                Text(title, color = p.text, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(subtitle, color = p.textMuted, fontSize = 11.sp, maxLines = 1)
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(7.dp), content = content)
    }
}

@Composable
private fun KvCycleRow(label: String, value: String, onClick: () -> Unit) {
    val p = LocalFlatPalette.current
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(label, color = p.textMuted, fontSize = 12.sp, maxLines = 1)
        Text(
            text = "$value ▾",
            color = p.text,
            fontSize = 11.5.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 1,
            modifier = Modifier
                .clip(RoundedCornerShape(8.dp))
                .background(p.ctl)
                .clickable(onClick = onClick)
                .padding(horizontal = 9.dp, vertical = 4.dp)
        )
    }
}

@Composable
private fun KvTextRow(label: String, value: String) {
    val p = LocalFlatPalette.current
    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Text(label, color = p.textMuted, fontSize = 12.sp)
        Text(value, color = p.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
    }
}

@Composable
private fun KvMonoRow(label: String, value: String) {
    val p = LocalFlatPalette.current
    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Text(label, color = p.textMuted, fontSize = 12.sp)
        Text(value, color = p.accentText, fontSize = 11.5.sp, fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/** Choix du programme lancé, parmi ceux trouvés dans le dossier du jeu. */
@Composable
private fun ExecutableRow(game: GameProfile, onPick: (String) -> Unit) {
    val choices by produceState(emptyList<String>(), game.path) {
        value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            fr.stephan.mdosbox.core.DOSExecutableInspector.scanFolder(java.io.File(game.path))
                .filter { it.format.isDosCompatible }
                .map { it.relativePath }
        }
    }
    var open by remember(game.id) { mutableStateOf(false) }
    Box(Modifier.fillMaxWidth().clickable(enabled = choices.isNotEmpty()) { open = true }) {
        KvMonoRow(
            Localization.t("card.drive.exe"),
            game.executable.ifBlank { if (game.isZip) ".ZIP (menu)" else "C:\\>" } + if (choices.isNotEmpty()) " ▾" else ""
        )
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            choices.forEach { exe ->
                DropdownMenuItem(
                    text = { Text(exe, fontSize = 12.sp, fontFamily = FontFamily.Monospace) },
                    onClick = { open = false; onPick(exe) }
                )
            }
        }
    }
}

@Composable
private fun SearchPill(value: String, onChange: (String) -> Unit) {
    val p = LocalFlatPalette.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(34.dp)
            .clip(CircleShape)
            .background(p.field)
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Icon(Icons.Rounded.Search, null, tint = p.textMuted, modifier = Modifier.size(16.dp))
        Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
            if (value.isEmpty()) {
                Text(Localization.t("side.search"), color = p.textMuted, fontSize = 12.5.sp)
            }
            BasicTextField(
                value = value,
                onValueChange = onChange,
                singleLine = true,
                textStyle = TextStyle(color = p.text, fontSize = 12.5.sp),
                cursorBrush = SolidColor(p.accent),
                modifier = Modifier.fillMaxWidth()
            )
        }
    }
}

@Composable
private fun FilterPill(
    modifier: Modifier,
    label: String,
    count: Int,
    active: Boolean,
    onClick: () -> Unit
) {
    val p = LocalFlatPalette.current
    Row(
        modifier = modifier
            .height(30.dp)
            .clip(CircleShape)
            .background(if (active) p.accent else p.ctl)
            .clickable(onClick = onClick)
            .padding(horizontal = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween
    ) {
        Text(
            label,
            color = if (active) p.onAccent else p.text,
            fontSize = 12.sp,
            fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
            maxLines = 1
        )
        Text(
            "$count",
            color = if (active) p.onAccent.copy(alpha = 0.85f) else p.textMuted,
            fontSize = 11.sp
        )
    }
}

@Composable
fun FlatActionButton(
    text: String,
    primary: Boolean = false,
    large: Boolean = false,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    val p = LocalFlatPalette.current
    Box(
        modifier = modifier
            .height(if (large) 36.dp else 30.dp)
            .clip(RoundedCornerShape(9.dp))
            .background(if (primary) p.accent else p.ctl)
            .clickable(onClick = onClick)
            .padding(horizontal = if (large) 14.dp else 11.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = text,
            color = if (primary) p.onAccent else p.text,
            fontSize = if (large) 13.sp else 12.sp,
            fontWeight = if (primary || large) FontWeight.SemiBold else FontWeight.Medium,
            maxLines = 1
        )
    }
}

@Composable
fun FlatIconSquareButton(
    icon: ImageVector,
    contentDesc: String,
    size: Int = 30,
    onClick: () -> Unit
) {
    val p = LocalFlatPalette.current
    Box(
        modifier = Modifier
            .size(size.dp)
            .clip(RoundedCornerShape(9.dp))
            .background(p.ctl)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        Icon(icon, contentDesc, tint = p.text, modifier = Modifier.size(16.dp))
    }
}

/** Résolution et fréquence réelles de l'écran de l'appareil. */
@Composable
private fun displaySummary(): String {
    val ctx = androidx.compose.ui.platform.LocalContext.current
    val dm = ctx.resources.displayMetrics
    val hz = (ctx.display?.refreshRate ?: 60f).let { Math.round(it) }
    val w = maxOf(dm.widthPixels, dm.heightPixels)
    val h = minOf(dm.widthPixels, dm.heightPixels)
    return "$w × $h · $hz Hz"
}
