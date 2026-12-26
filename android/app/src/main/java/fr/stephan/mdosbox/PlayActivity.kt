package fr.stephan.mdosbox

import android.graphics.Bitmap
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.Bundle
import android.os.Environment
import android.view.KeyEvent
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.hypot
import kotlin.math.roundToInt
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import fr.stephan.mdosbox.core.*
import fr.stephan.mdosbox.theme.FlatRoundTheme
import fr.stephan.mdosbox.ui.AudioOstOverlay
import fr.stephan.mdosbox.ui.CRTGLSurfaceView
import fr.stephan.mdosbox.ui.InvestigationNotebookOverlay
import fr.stephan.mdosbox.ui.MagnifierOverlay
import fr.stephan.mdosbox.ui.TimeMachineOverlay
import kotlinx.coroutines.delay
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean

class PlayActivity : ComponentActivity() {
    private val running = AtomicBoolean(false)
    private val paused = AtomicBoolean(false)
    private var emuThread: Thread? = null
    private var audioTrack: AudioTrack? = null
    private var wavRecorder = WavRecorder(48000, 2)
    private lateinit var repo: LibraryRepository
    private var gameId: String = "prompt"
    private var glView: CRTGLSurfaceView? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        hideSystemBars()

        repo = LibraryRepository(this)
        val settings = repo.loadSettings()
        Localization.init(this, settings.languageCode)

        val games = repo.loadGames()
        val requestedId = intent.getStringExtra(EXTRA_GAME_ID)
        val game = games.firstOrNull { it.id == requestedId }
        gameId = game?.id ?: "prompt"

        setContent {
            FlatRoundTheme(settings.theme) {
                var showKeyboard by remember { mutableStateOf(false) }
                var showPad by remember { mutableStateOf(game?.inputMode == InputControlMode.GAMEPAD) }
                var activeShader by remember { mutableStateOf(game?.shader ?: settings.defaultShader) }
                var stylusDirect by remember { mutableStateOf((game?.inputMode ?: InputControlMode.STYLUS_DIRECT) == InputControlMode.STYLUS_DIRECT) }
                var isPaused by remember { mutableStateOf(false) }
                var toastText by remember { mutableStateOf<String?>(null) }

                var showNotebook by remember { mutableStateOf(false) }
                var showMagnifier by remember { mutableStateOf(false) }
                var showTimeMachine by remember { mutableStateOf(false) }
                var showAudioOst by remember { mutableStateOf(false) }
                var frozenFrame by remember { mutableStateOf<Bitmap?>(null) }
                var tmEntries by remember { mutableStateOf(TimeMachineStore.listEntries(repo.timeMachineDir(gameId))) }
                var activeSoundfont by remember { mutableStateOf(repo.selectedSoundfont(settings.defaultSoundfontName)?.name ?: "") }
                var isRecordingOst by remember { mutableStateOf(false) }
                val uiPrefs = remember { getSharedPreferences("ui", MODE_PRIVATE) }
                var fullScreen by remember { mutableStateOf(uiPrefs.getBoolean("fullscreen", false)) }
                fun toggleFullScreen() {
                    fullScreen = !fullScreen
                    uiPrefs.edit().putBoolean("fullscreen", fullScreen).apply()
                }

                val modalOpen = showNotebook || showMagnifier || showTimeMachine || showAudioOst
                LaunchedEffect(modalOpen, isPaused) {
                    paused.set(isPaused || modalOpen)
                }

                // Auto-effacement discret du toast après 2,4 s
                LaunchedEffect(toastText) {
                    if (toastText != null) {
                        delay(2400)
                        toastText = null
                    }
                }

                // Time Machine automatique toutes les 5 minutes (pellicule anti-impasse)
                LaunchedEffect(gameId) {
                    while (true) {
                        delay(5 * 60 * 1000L)
                        if (running.get() && !paused.get()) {
                            val bmp = glView?.captureFrameBitmap()
                            val created = TimeMachineStore.captureSnapshot(
                                dir = repo.timeMachineDir(gameId),
                                isAuto = true,
                                frameBitmap = bmp
                            ) { f -> EngineBridge.nativeSaveState(f.absolutePath) }
                            if (created != null) {
                                tmEntries = TimeMachineStore.listEntries(repo.timeMachineDir(gameId))
                            }
                        }
                    }
                }

                LaunchedEffect(gameId) {
                    startEmulationAsync(game, settings.defaultSoundfontName) { err ->
                        toastText = err
                    }
                }

                Box(modifier = Modifier.fillMaxSize()) {
                    Row(
                        modifier = Modifier
                            .fillMaxSize()
                            .background(Color(0xFF09090B))
                    ) {
                        // Rail gauche (Stylet, Clavier, Pad, Shader cyclique, Carnet, Loupe)
                        if (!fullScreen) {
                            Column(
                                modifier = Modifier
                                    .width(64.dp)
                                    .fillMaxHeight()
                                    .background(Color(0xFF131316))
                                    .border(0.5.dp, Color(0x14FFFFFF))
                                    .padding(vertical = 8.dp, horizontal = 8.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                RailButton(
                                    icon = Icons.Rounded.Edit,
                                    label = Localization.androidString("and.rail.stylus"),
                                    active = stylusDirect
                                ) {
                                    stylusDirect = !stylusDirect
                                    glView?.inputMode = if (stylusDirect) InputControlMode.STYLUS_DIRECT else InputControlMode.TOUCH_RELATIVE
                                }
                                RailButton(
                                    icon = Icons.Rounded.Keyboard,
                                    label = Localization.androidString("and.rail.kb"),
                                    active = showKeyboard
                                ) { showKeyboard = !showKeyboard }
                                RailButton(
                                    icon = Icons.Rounded.SportsEsports,
                                    label = Localization.androidString("and.rail.pad"),
                                    active = showPad
                                ) { showPad = !showPad }
                                RailButton(
                                    icon = Icons.Rounded.AutoAwesome,
                                    label = activeShader.shortLabel,
                                    active = activeShader != ShaderMode.NONE && activeShader != ShaderMode.SHARP
                                ) {
                                    val next = activeShader.next()
                                    activeShader = next
                                    glView?.shaderMode = next
                                    toastText = Localization.t(next.locKey)
                                    if (game != null) {
                                        val updated = repo.loadGames().map { if (it.id == game.id) it.copy(shader = next) else it }
                                        repo.saveGames(updated)
                                    }
                                }
                                RailButton(
                                    icon = Icons.Rounded.Draw,
                                    label = Localization.androidString("and.rail.notebook"),
                                    active = showNotebook
                                ) {
                                    frozenFrame = glView?.captureFrameBitmap()
                                    showNotebook = true
                                }
                                RailButton(
                                    icon = Icons.Rounded.ZoomIn,
                                    label = Localization.androidString("and.rail.magnifier"),
                                    active = showMagnifier
                                ) {
                                    frozenFrame = glView?.captureFrameBitmap()
                                    showMagnifier = true
                                }
                            }
                        }

                        // Zone centrale : écran DOS GLES3 + overlays clavier / pad
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .fillMaxHeight()
                        ) {
                            Column(modifier = Modifier.fillMaxSize()) {
                                Box(modifier = Modifier.weight(1f).fillMaxWidth()) {
                                    AndroidView(
                                        modifier = Modifier.fillMaxSize(),
                                        factory = { ctx ->
                                            CRTGLSurfaceView(
                                                context = ctx,
                                                shaderMode = activeShader,
                                                aspect43 = game?.aspect43 ?: true,
                                                inputMode = game?.inputMode ?: InputControlMode.STYLUS_DIRECT,
                                                stylusHoverEnabled = settings.stylusHoverEnabled,
                                                stylusButtonRightClick = settings.stylusButtonRightClick
                                            ).also { glView = it }
                                        }
                                    )

                                    if (showPad) {
                                        TouchGamepadOverlay(
                                            modifier = Modifier.align(Alignment.BottomCenter).fillMaxWidth().padding(16.dp)
                                        )
                                    }

                                    if (toastText != null) {
                                        Text(
                                            text = toastText!!,
                                            color = Color(0xFFF5F5F7),
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            modifier = Modifier
                                                .align(Alignment.TopCenter)
                                                .padding(top = 12.dp)
                                                .clip(RoundedCornerShape(9.dp))
                                                .background(Color(0xCC232327))
                                                .padding(horizontal = 14.dp, vertical = 6.dp)
                                        )
                                    }
                                }

                                if (showKeyboard) {
                                    CompactDosKeyboard()
                                }
                            }
                        }

                        // Rail droit (Time Machine, Save 1, Load 1, Audio/OST, Pause, Quitter)
                        if (!fullScreen) {
                            Column(
                                modifier = Modifier
                                    .width(64.dp)
                                    .fillMaxHeight()
                                    .background(Color(0xFF131316))
                                    .border(0.5.dp, Color(0x14FFFFFF))
                                    .padding(vertical = 8.dp, horizontal = 8.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                RailButton(
                                    icon = Icons.Rounded.History,
                                    label = Localization.androidString("and.rail.tm"),
                                    active = showTimeMachine
                                ) {
                                    tmEntries = TimeMachineStore.listEntries(repo.timeMachineDir(gameId))
                                    showTimeMachine = true
                                }
                                RailButton(icon = Icons.Rounded.Save, label = Localization.androidString("and.rail.save")) {
                                    val bmp = glView?.captureFrameBitmap()
                                    val ok = EngineBridge.nativeSaveState(repo.stateFile(gameId, 1).absolutePath)
                                    TimeMachineStore.captureSnapshot(repo.timeMachineDir(gameId), false, bmp) { f ->
                                        EngineBridge.nativeSaveState(f.absolutePath)
                                    }
                                    if (ok) toastText = Localization.androidString("and.saved")
                                }
                                RailButton(icon = Icons.Rounded.Restore, label = Localization.androidString("and.rail.load")) {
                                    val ok = EngineBridge.nativeLoadState(repo.stateFile(gameId, 1).absolutePath)
                                    if (ok) toastText = Localization.androidString("and.loaded")
                                }
                                RailButton(
                                    icon = if (isRecordingOst) Icons.Rounded.FiberManualRecord else Icons.Rounded.MusicNote,
                                    label = if (isRecordingOst) "REC" else Localization.androidString("and.rail.audio"),
                                    active = showAudioOst,
                                    danger = isRecordingOst
                                ) {
                                    showAudioOst = true
                                }
                                RailButton(
                                    icon = if (isPaused) Icons.Rounded.PlayArrow else Icons.Rounded.Pause,
                                    label = Localization.androidString("and.rail.pause"),
                                    active = isPaused
                                ) {
                                    isPaused = !isPaused
                                    paused.set(isPaused)
                                }
                                RailButton(
                                    icon = Icons.Rounded.Fullscreen,
                                    label = Localization.androidString("and.rail.full")
                                ) { toggleFullScreen() }
                                Spacer(Modifier.weight(1f))
                                RailButton(
                                    icon = Icons.Rounded.Close,
                                    label = Localization.androidString("and.rail.quit"),
                                    danger = true
                                ) {
                                    finish()
                                }
                            }
                        }
                    }

                    if (fullScreen) {
                        Box(
                            modifier = Modifier
                                .align(Alignment.TopEnd)
                                .padding(10.dp)
                                .size(34.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .background(Color(0x99131316))
                                .clickable { toggleFullScreen() },
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(
                                Icons.Rounded.FullscreenExit,
                                Localization.androidString("and.rail.full"),
                                tint = Color(0x99F5F5F7),
                                modifier = Modifier.size(20.dp)
                            )
                        }
                    }

                    if (showNotebook) {
                        InvestigationNotebookOverlay(
                            noteFile = repo.noteImageFile(gameId),
                            gameFrame = frozenFrame,
                            onClose = { showNotebook = false }
                        )
                    }
                    if (showMagnifier) {
                        MagnifierOverlay(
                            frame = frozenFrame,
                            onAnnotateInNotebook = {
                                showMagnifier = false
                                showNotebook = true
                            },
                            onClose = { showMagnifier = false }
                        )
                    }
                    if (showTimeMachine) {
                        TimeMachineOverlay(
                            entries = tmEntries,
                            onCaptureNow = {
                                val bmp = glView?.captureFrameBitmap()
                                val created = TimeMachineStore.captureSnapshot(
                                    dir = repo.timeMachineDir(gameId),
                                    isAuto = false,
                                    frameBitmap = bmp
                                ) { f -> EngineBridge.nativeSaveState(f.absolutePath) }
                                if (created != null) {
                                    tmEntries = TimeMachineStore.listEntries(repo.timeMachineDir(gameId))
                                    toastText = Localization.androidString("and.saved")
                                }
                            },
                            onRestore = { entry ->
                                val ok = EngineBridge.nativeLoadState(entry.stateFile.absolutePath)
                                showTimeMachine = false
                                if (ok) toastText = Localization.androidString("and.loaded")
                            },
                            onClose = { showTimeMachine = false }
                        )
                    }
                    if (showAudioOst) {
                        AudioOstOverlay(
                            repo = repo,
                            activeSoundfont = activeSoundfont,
                            isRecordingOst = isRecordingOst,
                            onSelectSoundfont = { sfName ->
                                activeSoundfont = sfName
                                EngineBridge.nativeSetOption("dosbox_pure_midi", sfName)
                                val updated = repo.loadSettings().copy(defaultSoundfontName = sfName)
                                repo.saveSettings(updated)
                                toastText = sfName
                            },
                            onToggleRecordOst = {
                                if (isRecordingOst) {
                                    val saved = wavRecorder.stop()
                                    isRecordingOst = false
                                    if (saved != null) {
                                        toastText = "${Localization.androidString("and.ost.saved")}: ${saved.name}"
                                    }
                                } else {
                                    val stamp = SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date())
                                    val safeName = (game?.title ?: "dos").replace(Regex("[^A-Za-z0-9]+"), "_").take(24)
                                    val publicMusic = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC), "mDOSBOX")
                                    val outDir = if (publicMusic.mkdirs() || publicMusic.isDirectory) publicMusic else repo.ostDir
                                    val target = File(outDir, "${safeName}_$stamp.wav")
                                    if (wavRecorder.start(target)) {
                                        isRecordingOst = true
                                        toastText = "● REC OST (${target.name})"
                                    }
                                }
                            },
                            onClose = { showAudioOst = false }
                        )
                    }
                }
            }
        }
    }

    override fun onDestroy() {
        stopEmulationLoop()
        super.onDestroy()
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        val retroKey = mapAndroidKeyToRetro(event.keyCode)
        if (retroKey != null) {
            val down = event.action == KeyEvent.ACTION_DOWN
            EngineBridge.nativeSendKey(retroKey, event.unicodeChar, down)
            return true
        }
        return super.dispatchKeyEvent(event)
    }

    private fun startEmulationAsync(game: GameProfile?, preferredSoundfont: String, onError: (String) -> Unit) {
        if (!running.compareAndSet(false, true)) return
        emuThread = Thread {
            val loaded = EngineBridge.ensureCoreLoaded(this, repo)
            val started = if (loaded) {
                if (game != null) {
                    EngineBridge.applyGameOptions(game, repo, preferredSoundfont)
                    val target = repo.prepareLaunchTarget(game)
                    EngineBridge.nativeStartGame(target.absolutePath)
                } else {
                    EngineBridge.nativeStartGame("")
                }
            } else {
                false
            }
            if (!started || !running.get()) {
                running.set(false)
                if (!started) {
                    runOnUiThread { onError(Localization.t("err.engineMissing")) }
                }
                return@Thread
            }

            val info = EngineBridge.nativeCopyVideoInfo()
            val rate = info[3].coerceIn(22050, 48000)
            val minBuf = AudioTrack.getMinBufferSize(rate, AudioFormat.CHANNEL_OUT_STEREO, AudioFormat.ENCODING_PCM_16BIT)
            val track = AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_GAME)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setSampleRate(rate)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_STEREO)
                        .build()
                )
                .setBufferSizeInBytes(maxOf(minBuf * 2, 8192))
                .setTransferMode(AudioTrack.MODE_STREAM)
                .build()
            track.play()
            audioTrack = track

            val audioBuf = ShortArray(4096)
            val frameNs = 1_000_000_000L / 60L
            while (running.get()) {
                val start = System.nanoTime()
                if (!paused.get()) {
                    val alive = EngineBridge.nativeStepFrame()
                    if (!alive) {
                        runOnUiThread { finish() }
                        break
                    }
                    val count = EngineBridge.nativeDrainAudio(audioBuf)
                    if (count > 0) {
                        track.write(audioBuf, 0, count, AudioTrack.WRITE_NON_BLOCKING)
                        if (wavRecorder.isRecording) {
                            wavRecorder.writeSamples(audioBuf, count)
                        }
                    }
                }
                val elapsed = System.nanoTime() - start
                val sleepMs = (frameNs - elapsed) / 1_000_000L
                if (sleepMs > 0) {
                    try { Thread.sleep(sleepMs) } catch (_: InterruptedException) { break }
                }
            }
        }.apply {
            name = "mDOSBOX-Emu"
            start()
        }
    }

    private fun stopEmulationLoop() {
        running.set(false)
        if (wavRecorder.isRecording) {
            wavRecorder.stop()
        }
        emuThread?.interrupt()
        emuThread?.join(1000)
        emuThread = null
        try {
            audioTrack?.stop()
            audioTrack?.release()
        } catch (_: Exception) {}
        audioTrack = null
        EngineBridge.nativeStopGame()
    }

    private fun hideSystemBars() {
        WindowCompat.setDecorFitsSystemWindows(window, false)
        val ctrl = WindowInsetsControllerCompat(window, window.decorView)
        ctrl.hide(WindowInsetsCompat.Type.systemBars())
        ctrl.systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
    }

    private fun mapAndroidKeyToRetro(keyCode: Int): Int? = when (keyCode) {
        KeyEvent.KEYCODE_ENTER -> EngineBridge.RetroKey.RETURN
        KeyEvent.KEYCODE_ESCAPE -> EngineBridge.RetroKey.ESCAPE
        KeyEvent.KEYCODE_SPACE -> EngineBridge.RetroKey.SPACE
        KeyEvent.KEYCODE_DEL -> EngineBridge.RetroKey.BACKSPACE
        KeyEvent.KEYCODE_TAB -> EngineBridge.RetroKey.TAB
        KeyEvent.KEYCODE_DPAD_UP -> EngineBridge.RetroKey.UP
        KeyEvent.KEYCODE_DPAD_DOWN -> EngineBridge.RetroKey.DOWN
        KeyEvent.KEYCODE_DPAD_LEFT -> EngineBridge.RetroKey.LEFT
        KeyEvent.KEYCODE_DPAD_RIGHT -> EngineBridge.RetroKey.RIGHT
        in KeyEvent.KEYCODE_A..KeyEvent.KEYCODE_Z -> 'a'.code + (keyCode - KeyEvent.KEYCODE_A)
        in KeyEvent.KEYCODE_0..KeyEvent.KEYCODE_9 -> '0'.code + (keyCode - KeyEvent.KEYCODE_0)
        in KeyEvent.KEYCODE_F1..KeyEvent.KEYCODE_F10 -> EngineBridge.RetroKey.F1 + (keyCode - KeyEvent.KEYCODE_F1)
        else -> null
    }

    companion object {
        const val EXTRA_GAME_ID = "game_id"
    }
}

@Composable
private fun RailButton(
    icon: ImageVector,
    label: String,
    active: Boolean = false,
    danger: Boolean = false,
    onClick: () -> Unit
) {
    val bg = if (active) Color(0xFF84C2FF) else Color(0xFF232327)
    val fg = when {
        active -> Color(0xFF062847)
        danger -> Color(0xFFF79D9D)
        else -> Color(0xFFF5F5F7)
    }
    Column(
        modifier = Modifier
            .size(46.dp)
            .clip(RoundedCornerShape(13.dp))
            .background(bg)
            .clickable(onClick = onClick),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        Icon(icon, label, tint = fg, modifier = Modifier.size(18.dp))
        Text(label, color = fg, fontSize = 9.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
    }
}

@Composable
private fun CompactDosKeyboard() {

    val k = EngineBridge.RetroKey
    fun chars(text: String) = text.map { it.uppercase() to it.code }
    // Disposition AZERTY en français, QWERTY ailleurs : chaque touche envoie bien la lettre affichée
    val azerty = java.util.Locale.getDefault().language == "fr"
    val rows = listOf(
        listOf("ESC" to k.ESCAPE) + (1..12).map { "F$it" to k.F1 + it - 1 } + ("DEL" to 127),
        chars("1234567890-=") + ("⌫" to k.BACKSPACE),
        listOf("TAB" to k.TAB) + chars(if (azerty) "azertyuiop" else "qwertyuiop") + chars("[]"),
        chars(if (azerty) "qsdfghjklm" else "asdfghjkl;") + chars("'\\") + ("ENTRÉE" to k.RETURN),
        listOf("⇧" to k.LSHIFT) + chars(if (azerty) "wxcvbn" else "zxcvbnm") + chars(if (azerty) ",.;/" else ",./") + ("▲" to k.UP) + ("INS" to 277),
        listOf("CTRL" to k.LCTRL, "ALT" to k.LALT, "ESPACE" to k.SPACE, "HOME" to 278, "END" to 279, "PG↑" to 280, "PG↓" to 281, "◀" to k.LEFT, "▼" to k.DOWN, "▶" to k.RIGHT)
    )

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(Color(0xFF1C1C1F))
            .border(0.5.dp, Color(0x1AFFFFFF))
            .padding(horizontal = 6.dp, vertical = 6.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        for (row in rows) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                for ((label, code) in row) {
                    DosKeyCap(
                        label = label,
                        retroCode = code,
                        accent = code == k.RETURN,
                        modifier = Modifier.weight(
                            when (code) { k.SPACE -> 4f; k.RETURN -> 1.8f; else -> 1f }
                        )
                    )
                }
            }
        }
    }
}

@Composable
private fun DosKeyCap(label: String, retroCode: Int, accent: Boolean = false, modifier: Modifier = Modifier) {
    val bg = if (accent) Color(0xFF84C2FF) else Color(0xFF2C2C31)
    val fg = if (accent) Color(0xFF062847) else Color(0xFFF5F5F7)
    Box(
        modifier = modifier
            .height(30.dp)
            .clip(RoundedCornerShape(6.dp))
            .background(bg)
            .pointerInput(retroCode) {
                detectTapGestures(
                    onPress = {
                        val uni = if (retroCode in 32..126) retroCode else 0
                        EngineBridge.nativeSendKey(retroCode, uni, true)
                        tryAwaitRelease()
                        EngineBridge.nativeSendKey(retroCode, uni, false)
                    }
                )
            },
        contentAlignment = Alignment.Center
    ) {
        Text(label, color = fg, fontSize = 11.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
    }
}

@Composable
private fun TouchGamepadOverlay(modifier: Modifier = Modifier) {
    Row(
        modifier = modifier,
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.Bottom
    ) {
        // Main gauche : stick analogique tactile fluide (glisser pour avancer/tourner/strafe)
        AnalogMoveStick()

        // Main droite : bouton USE/B + pad de visée & tir tactile fluide
        Row(
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.Bottom
        ) {
            PadBtn(
                label = "USE",
                onPressChanged = { down ->
                    EngineBridge.nativeSetJoypadButton(EngineBridge.RetroPad.B, down)
                    EngineBridge.nativeSendKey(EngineBridge.RetroKey.SPACE, ' '.code, down)
                }
            )
            AimAndFirePad()
        }
    }
}

@Composable
private fun AnalogMoveStick() {
    var knobX by remember { mutableFloatStateOf(0f) }
    var knobY by remember { mutableFloatStateOf(0f) }
    var active by remember { mutableStateOf(false) }

    Box(
        modifier = Modifier
            .size(132.dp)
            .clip(CircleShape)
            .background(Color(0x771E1E22))
            .border(1.dp, if (active) Color(0x9984C2FF) else Color(0x33FFFFFF), CircleShape)
            .pointerInput(Unit) {
                val maxRadius = size.width * 0.34f
                val deadZone = 0.22f
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false)
                    active = true
                    val cx = size.width / 2f
                    val cy = size.height / 2f

                    fun updateDirection(px: Float, py: Float) {
                        var dx = px - cx
                        var dy = py - cy
                        val dist = hypot(dx, dy)
                        if (dist > maxRadius && dist > 0f) {
                            dx = dx / dist * maxRadius
                            dy = dy / dist * maxRadius
                        }
                        knobX = dx
                        knobY = dy
                        val nx = dx / maxRadius
                        val ny = dy / maxRadius
                        EngineBridge.nativeSetJoypadButton(EngineBridge.RetroPad.UP, ny < -deadZone)
                        EngineBridge.nativeSetJoypadButton(EngineBridge.RetroPad.DOWN, ny > deadZone)
                        EngineBridge.nativeSetJoypadButton(EngineBridge.RetroPad.LEFT, nx < -deadZone)
                        EngineBridge.nativeSetJoypadButton(EngineBridge.RetroPad.RIGHT, nx > deadZone)
                    }

                    updateDirection(down.position.x, down.position.y)
                    while (true) {
                        val event = awaitPointerEvent()
                        val ptr = event.changes.firstOrNull { it.id == down.id } ?: break
                        if (!ptr.pressed) {
                            ptr.consume()
                            break
                        }
                        updateDirection(ptr.position.x, ptr.position.y)
                        ptr.consume()
                    }
                    active = false
                    knobX = 0f
                    knobY = 0f
                    EngineBridge.nativeSetJoypadButton(EngineBridge.RetroPad.UP, false)
                    EngineBridge.nativeSetJoypadButton(EngineBridge.RetroPad.DOWN, false)
                    EngineBridge.nativeSetJoypadButton(EngineBridge.RetroPad.LEFT, false)
                    EngineBridge.nativeSetJoypadButton(EngineBridge.RetroPad.RIGHT, false)
                }
            },
        contentAlignment = Alignment.Center
    ) {
        Box(
            modifier = Modifier
                .offset { IntOffset(knobX.roundToInt(), knobY.roundToInt()) }
                .size(50.dp)
                .clip(CircleShape)
                .background(if (active) Color(0xCC84C2FF) else Color(0xAA2E2E34)),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                Icons.Rounded.OpenWith,
                contentDescription = null,
                tint = if (active) Color(0xFF062847) else Color(0xCCFFFFFF),
                modifier = Modifier.size(20.dp)
            )
        }
    }
}

@Composable
private fun AimAndFirePad() {
    var knobX by remember { mutableFloatStateOf(0f) }
    var knobY by remember { mutableFloatStateOf(0f) }
    var active by remember { mutableStateOf(false) }

    Box(
        modifier = Modifier
            .size(132.dp)
            .clip(CircleShape)
            .background(if (active) Color(0x5584C2FF) else Color(0x771E1E22))
            .border(1.dp, if (active) Color(0xCC84C2FF) else Color(0x4484C2FF), CircleShape)
            .pointerInput(Unit) {
                val maxRadius = size.width * 0.34f
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false)
                    active = true
                    val cx = size.width / 2f
                    val cy = size.height / 2f

                    // Appuyer sur le pad déclenche le tir (souris gauche + Ctrl + Pad A) et glisser ajuste la visée
                    EngineBridge.nativeSetMouse(0f, 0f, left = true, right = false, middle = false)
                    EngineBridge.nativeSetJoypadButton(EngineBridge.RetroPad.A, true)
                    EngineBridge.nativeSendKey(EngineBridge.RetroKey.LCTRL, 0, true)

                    while (true) {
                        val event = awaitPointerEvent()
                        val ptr = event.changes.firstOrNull { it.id == down.id } ?: break
                        if (!ptr.pressed) {
                            ptr.consume()
                            break
                        }
                        val delta = ptr.positionChange()
                        if (delta.x != 0f || delta.y != 0f) {
                            EngineBridge.nativeSetMouse(
                                delta.x * 1.45f,
                                delta.y * 1.05f,
                                left = true,
                                right = false,
                                middle = false
                            )
                        }
                        var dx = ptr.position.x - cx
                        var dy = ptr.position.y - cy
                        val dist = hypot(dx, dy)
                        if (dist > maxRadius && dist > 0f) {
                            dx = dx / dist * maxRadius
                            dy = dy / dist * maxRadius
                        }
                        knobX = dx
                        knobY = dy
                        ptr.consume()
                    }
                    active = false
                    knobX = 0f
                    knobY = 0f
                    EngineBridge.nativeSetMouse(0f, 0f, left = false, right = false, middle = false)
                    EngineBridge.nativeSetJoypadButton(EngineBridge.RetroPad.A, false)
                    EngineBridge.nativeSendKey(EngineBridge.RetroKey.LCTRL, 0, false)
                }
            },
        contentAlignment = Alignment.Center
    ) {
        Box(
            modifier = Modifier
                .offset { IntOffset(knobX.roundToInt(), knobY.roundToInt()) }
                .size(54.dp)
                .clip(CircleShape)
                .background(if (active) Color(0xEE84C2FF) else Color(0xBB84C2FF)),
            contentAlignment = Alignment.Center
        ) {
            Text(
                "FIRE",
                color = Color(0xFF062847),
                fontSize = 12.sp,
                fontWeight = FontWeight.ExtraBold
            )
        }
    }
}

@Composable
private fun PadBtn(label: String, onPressChanged: (Boolean) -> Unit) {
    var pressed by remember { mutableStateOf(false) }
    Box(
        modifier = Modifier
            .size(52.dp)
            .clip(CircleShape)
            .background(if (pressed) Color(0xCC84C2FF) else Color(0xAA232327))
            .border(0.8.dp, Color(0x33FFFFFF), CircleShape)
            .pointerInput(label) {
                detectTapGestures(
                    onPress = {
                        pressed = true
                        onPressChanged(true)
                        tryAwaitRelease()
                        pressed = false
                        onPressChanged(false)
                    }
                )
            },
        contentAlignment = Alignment.Center
    ) {
        Text(
            label,
            color = if (pressed) Color(0xFF062847) else Color.White,
            fontSize = 11.sp,
            fontWeight = FontWeight.Bold
        )
    }
}
