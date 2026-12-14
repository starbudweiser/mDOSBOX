package fr.stephan.mdosbox

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.Bundle
import android.view.KeyEvent
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import fr.stephan.mdosbox.core.*
import fr.stephan.mdosbox.theme.FlatRoundTheme
import fr.stephan.mdosbox.ui.CRTGLSurfaceView
import java.util.concurrent.atomic.AtomicBoolean

class PlayActivity : ComponentActivity() {
    private val running = AtomicBoolean(false)
    private val paused = AtomicBoolean(false)
    private var emuThread: Thread? = null
    private var audioTrack: AudioTrack? = null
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
                var crtEnabled by remember { mutableStateOf((game?.shader ?: settings.defaultShader) == ShaderMode.CRT_AUTO) }
                var stylusDirect by remember { mutableStateOf((game?.inputMode ?: InputControlMode.STYLUS_DIRECT) == InputControlMode.STYLUS_DIRECT) }
                var isPaused by remember { mutableStateOf(false) }
                var toastText by remember { mutableStateOf<String?>(null) }

                LaunchedEffect(gameId) {
                    startEmulationAsync(game, settings.defaultSoundfontName) { err ->
                        toastText = err
                    }
                }

                Row(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(Color(0xFF09090B))
                ) {
                    // Rail gauche (contrôles Huion Note E)
                    Column(
                        modifier = Modifier
                            .width(64.dp)
                            .fillMaxHeight()
                            .background(Color(0xFF131316))
                            .border(0.5.dp, Color(0x14FFFFFF))
                            .padding(vertical = 12.dp, horizontal = 8.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(10.dp)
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
                            icon = Icons.Rounded.Tv,
                            label = Localization.androidString("and.rail.crt"),
                            active = crtEnabled
                        ) {
                            crtEnabled = !crtEnabled
                            glView?.shaderMode = if (crtEnabled) ShaderMode.CRT_AUTO else ShaderMode.SHARP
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
                                            shaderMode = if (crtEnabled) ShaderMode.CRT_AUTO else ShaderMode.SHARP,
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

                    // Rail droit (Save state / Load state / Pause / Quitter)
                    Column(
                        modifier = Modifier
                            .width(64.dp)
                            .fillMaxHeight()
                            .background(Color(0xFF131316))
                            .border(0.5.dp, Color(0x14FFFFFF))
                            .padding(vertical = 12.dp, horizontal = 8.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        RailButton(icon = Icons.Rounded.Save, label = Localization.androidString("and.rail.save")) {
                            val ok = EngineBridge.nativeSaveState(repo.stateFile(gameId, 1).absolutePath)
                            if (ok) toastText = Localization.androidString("and.saved")
                        }
                        RailButton(icon = Icons.Rounded.Restore, label = Localization.androidString("and.rail.load")) {
                            val ok = EngineBridge.nativeLoadState(repo.stateFile(gameId, 1).absolutePath)
                            if (ok) toastText = Localization.androidString("and.loaded")
                        }
                        RailButton(
                            icon = if (isPaused) Icons.Rounded.PlayArrow else Icons.Rounded.Pause,
                            label = Localization.androidString("and.rail.pause"),
                            active = isPaused
                        ) {
                            isPaused = !isPaused
                            paused.set(isPaused)
                        }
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
    val row1 = listOf(
        "ESC" to EngineBridge.RetroKey.ESCAPE,
        "F1" to EngineBridge.RetroKey.F1,
        "F5" to EngineBridge.RetroKey.F5,
        "F8" to EngineBridge.RetroKey.F8,
        "1" to '1'.code,
        "2" to '2'.code,
        "3" to '3'.code,
        "Y" to 'y'.code,
        "N" to 'n'.code,
        "CTRL" to EngineBridge.RetroKey.LCTRL,
        "ALT" to EngineBridge.RetroKey.LALT,
        "ENTRÉE" to EngineBridge.RetroKey.RETURN
    )
    val row2 = listOf(
        "◀" to EngineBridge.RetroKey.LEFT,
        "▲" to EngineBridge.RetroKey.UP,
        "▼" to EngineBridge.RetroKey.DOWN,
        "▶" to EngineBridge.RetroKey.RIGHT,
        "ESPACE" to EngineBridge.RetroKey.SPACE,
        "TAB" to EngineBridge.RetroKey.TAB,
        "⌫" to EngineBridge.RetroKey.BACKSPACE
    )

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .background(Color(0xFF1C1C1F))
            .border(0.5.dp, Color(0x1AFFFFFF))
            .padding(horizontal = 10.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            for ((label, code) in row1) {
                DosKeyCap(
                    label = label,
                    retroCode = code,
                    accent = code == EngineBridge.RetroKey.RETURN,
                    widthDp = if (code == EngineBridge.RetroKey.RETURN) 68 else 42
                )
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            for ((label, code) in row2) {
                DosKeyCap(
                    label = label,
                    retroCode = code,
                    widthDp = if (code == EngineBridge.RetroKey.SPACE) 160 else 48
                )
            }
        }
    }
}

@Composable
private fun DosKeyCap(label: String, retroCode: Int, accent: Boolean = false, widthDp: Int = 42) {
    val bg = if (accent) Color(0xFF84C2FF) else Color(0xFF2C2C31)
    val fg = if (accent) Color(0xFF062847) else Color(0xFFF5F5F7)
    Box(
        modifier = Modifier
            .width(widthDp.dp)
            .height(32.dp)
            .clip(RoundedCornerShape(7.dp))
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
        // D-Pad gauche
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
            PadBtn("▲", EngineBridge.RetroPad.UP)
            Row(horizontalArrangement = Arrangement.spacedBy(28.dp)) {
                PadBtn("◀", EngineBridge.RetroPad.LEFT)
                PadBtn("▶", EngineBridge.RetroPad.RIGHT)
            }
            PadBtn("▼", EngineBridge.RetroPad.DOWN)
        }
        // Boutons A / B droite
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            PadBtn("B", EngineBridge.RetroPad.B)
            PadBtn("A", EngineBridge.RetroPad.A, accent = true)
        }
    }
}

@Composable
private fun PadBtn(label: String, padId: Int, accent: Boolean = false) {
    Box(
        modifier = Modifier
            .size(48.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(if (accent) Color(0xBB84C2FF) else Color(0xAA232327))
            .pointerInput(padId) {
                detectTapGestures(
                    onPress = {
                        EngineBridge.nativeSetJoypadButton(padId, true)
                        tryAwaitRelease()
                        EngineBridge.nativeSetJoypadButton(padId, false)
                    }
                )
            },
        contentAlignment = Alignment.Center
    ) {
        Text(label, color = if (accent) Color(0xFF062847) else Color.White, fontSize = 14.sp, fontWeight = FontWeight.Bold)
    }
}
