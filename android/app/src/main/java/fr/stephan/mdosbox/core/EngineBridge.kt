package fr.stephan.mdosbox.core

import android.content.Context
import java.io.File
import java.nio.ByteBuffer

object EngineBridge {
    init {
        System.loadLibrary("mdosbox_bridge")
    }

    external fun nativeLoadCore(corePath: String, systemDir: String, saveDir: String): Boolean
    external fun nativeSetOption(key: String, value: String)
    external fun nativeStartGame(contentPath: String): Boolean
    external fun nativeStepFrame(): Boolean
    external fun nativeStopGame()
    external fun nativeCopyVideoInfo(): IntArray
    external fun nativeCopyVideoFrame(directByteBuffer: ByteBuffer): Boolean
    external fun nativeDrainAudio(outArray: ShortArray): Int
    external fun nativeSetPointer(normX: Float, normY: Float, pressed: Boolean)
    external fun nativeSetMouse(dx: Float, dy: Float, left: Boolean, right: Boolean, middle: Boolean)
    external fun nativeSetJoypadButton(buttonId: Int, pressed: Boolean)
    external fun nativeSendKey(retroKeycode: Int, unicodeChar: Int, down: Boolean)
    external fun nativeSaveState(filePath: String): Boolean
    external fun nativeLoadState(filePath: String): Boolean
    external fun nativeGetLogs(): String

    fun ensureCoreLoaded(context: Context, repo: LibraryRepository): Boolean {
        repo.ensureBundledSoundfont()
        val corePath = File(context.applicationInfo.nativeLibraryDir, "libdosbox_pure.so").absolutePath
        return nativeLoadCore(corePath, repo.systemDir.absolutePath, repo.savesDir.absolutePath)
    }

    fun applyGameOptions(game: GameProfile, repo: LibraryRepository, preferredSoundfont: String = "") {
        repo.ensureBundledSoundfont()
        val cycles = game.cpuCycles.trim().lowercase()
        val pureCycles = when {
            cycles.isEmpty() || cycles == "auto" -> "auto"
            cycles == "max" -> "max"
            else -> cycles
        }
        nativeSetOption("dosbox_pure_cycles", pureCycles)
        nativeSetOption("dosbox_pure_cputype", game.cpuArch.pureValue)
        nativeSetOption("dosbox_pure_memory_size", game.ramMB.coerceIn(4, 64).toString())
        nativeSetOption("dosbox_pure_sblaster_type", game.soundCard.pureValue)
        nativeSetOption("dosbox_pure_gus", if (game.soundCard == SoundCard.GUS) "true" else "false")
        nativeSetOption("dosbox_pure_aspect_correction", if (game.aspect43) "true" else "false")
        nativeSetOption("dosbox_pure_force60fps", "true")
        nativeSetOption("dosbox_pure_auto_mapping", "true")
        nativeSetOption(
            "dosbox_pure_mouse_input",
            if (game.inputMode == InputControlMode.STYLUS_DIRECT) "direct" else "pad"
        )

        val sf2 = repo.selectedSoundfont(preferredSoundfont)
        val midiVal = when (game.midiSynth) {
            MidiSynth.MT32 -> if (repo.hasMt32Roms()) "mt32" else (sf2?.name ?: "none")
            MidiSynth.FLUIDSYNTH -> sf2?.name ?: "none"
            MidiSynth.NONE -> "none"
        }
        nativeSetOption("dosbox_pure_midi", midiVal)
    }

    // Codes RetroKey (compatibles libretro.h)
    object RetroKey {
        const val BACKSPACE = 8
        const val TAB = 9
        const val RETURN = 13
        const val ESCAPE = 27
        const val SPACE = 32
        const val UP = 273
        const val DOWN = 274
        const val RIGHT = 275
        const val LEFT = 276
        const val F1 = 282
        const val F2 = 283
        const val F3 = 284
        const val F4 = 285
        const val F5 = 286
        const val F6 = 287
        const val F7 = 288
        const val F8 = 289
        const val F9 = 290
        const val F10 = 291
        const val LSHIFT = 304
        const val LCTRL = 306
        const val LALT = 308
    }

    // Boutons Joypad Libretro
    object RetroPad {
        const val B = 0
        const val Y = 1
        const val SELECT = 2
        const val START = 3
        const val UP = 4
        const val DOWN = 5
        const val LEFT = 6
        const val RIGHT = 7
        const val A = 8
        const val X = 9
    }
}
