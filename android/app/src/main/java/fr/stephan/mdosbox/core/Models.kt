package fr.stephan.mdosbox.core

import java.util.UUID

enum class PastelColor(val key: String) {
    CORAL("coral"),
    CYAN("cyan"),
    PEACH("peach"),
    LAV("lav"),
    LILAC("lilac"),
    MINT("mint");

    companion object {
        fun fromKey(k: String?): PastelColor = entries.firstOrNull { it.key == k } ?: CYAN
    }
}

enum class ShaderMode(val key: String, val locKey: String, val shortLabel: String) {
    CRT_AUTO("crtAuto", "shader.crtAuto", "CRT"),
    VGA_RESTORE("vgaRestore", "shader.vgaRestore", "VGA 24"),
    GOUACHE_HDR("gouacheHdr", "shader.gouacheHdr", "Gouache"),
    HD2D_LIVING("hd2dLiving", "shader.hd2dLiving", "HD-2D"),
    GOUACHE_HD2D("gouacheHd2d", "shader.gouacheHd2d", "G+HD2D"),
    SHARP("sharp", "shader.sharp", "Sharp"),
    NONE("none", "shader.none", "Brut");

    fun next(): ShaderMode {
        val list = entries
        return list[(list.indexOf(this) + 1) % list.size]
    }

    companion object {
        fun fromKey(k: String?): ShaderMode = entries.firstOrNull { it.key == k } ?: CRT_AUTO
    }
}

enum class SoundCard(val key: String, val locKey: String, val pureValue: String, val shortTag: String) {
    SB16("sb16", "sound.sb16", "sb16", "SB16"),
    SBPRO2("sbpro2", "sound.sbpro2", "sbpro2", "SB Pro"),
    ADLIB("adlib", "sound.adlib", "none", "AdLib"),
    GUS("gus", "sound.gus", "sb16", "GUS"),
    NONE("none", "sound.none", "none", "PC Spk");

    companion object {
        fun fromKey(k: String?): SoundCard = entries.firstOrNull { it.key == k } ?: SB16
    }
}

enum class MidiSynth(val key: String, val locKey: String, val shortTag: String?) {
    FLUIDSYNTH("fluidsynth", "midi.fluidsynth", "SC-55"),
    MT32("mt32", "midi.mt32", "MT-32"),
    NONE("none", "midi.none", null);

    companion object {
        fun fromKey(k: String?): MidiSynth = entries.firstOrNull { it.key == k } ?: FLUIDSYNTH
    }
}

enum class CPUCore(val key: String, val locKey: String) {
    DYNAMIC("dynamic", "core.dynamic"),
    NORMAL("normal", "core.normal"),
    AUTO("auto", "core.auto");

    companion object {
        fun fromKey(k: String?): CPUCore = entries.firstOrNull { it.key == k } ?: AUTO
    }
}

enum class CPUArch(val key: String, val locKey: String, val pureValue: String) {
    PENTIUM("pentium", "arch.pentium", "pentium_slow"),
    I486("486dx2", "arch.486dx2", "486_slow"),
    I386("386dx", "arch.386dx", "386_slow"),
    I286("286", "arch.286", "386_prefetch");

    companion object {
        fun fromKey(k: String?): CPUArch = entries.firstOrNull { it.key == k } ?: PENTIUM
    }
}

enum class InputControlMode(val key: String) {
    STYLUS_DIRECT("stylus_direct"),
    TOUCH_RELATIVE("touch_relative"),
    GAMEPAD("gamepad");

    companion object {
        fun fromKey(k: String?): InputControlMode = entries.firstOrNull { it.key == k } ?: STYLUS_DIRECT
    }
}

enum class AppThemeMode(val key: String) {
    DARK("dark"),
    LIGHT("light"),
    AUTO("auto");

    companion object {
        fun fromKey(k: String?): AppThemeMode = entries.firstOrNull { it.key == k } ?: DARK
    }
}

enum class LibraryFilter {
    ALL, FAVORITES, RECENT, MT32
}

data class GameProfile(
    val id: String = UUID.randomUUID().toString().lowercase(),
    val title: String,
    val studio: String = "",
    val year: Int = 1994,
    val genre: String = "DOS",
    val color: PastelColor = PastelColor.CYAN,
    val path: String, // Dossier DOS ou archive .ZIP
    val executable: String = "",
    val arguments: String = "",
    val shader: ShaderMode = ShaderMode.CRT_AUTO,
    val aspect43: Boolean = true,
    val soundCard: SoundCard = SoundCard.SB16,
    val midiSynth: MidiSynth = MidiSynth.FLUIDSYNTH,
    val volume: Int = 85,
    val cpuCore: CPUCore = CPUCore.AUTO,
    val cpuArch: CPUArch = CPUArch.PENTIUM,
    val cpuCycles: String = "auto",
    val ramMB: Int = 16,
    val xms: Boolean = true,
    val ems: Boolean = true,
    val inputMode: InputControlMode = InputControlMode.STYLUS_DIRECT,
    val isFavorite: Boolean = false,
    val playtimeSeconds: Int = 0,
    val lastPlayedAt: Long? = null,
    val matchedDatabaseId: String? = null
) {
    val isZip: Boolean
        get() = path.lowercase().endsWith(".zip")

    val monogram: String
        get() {
            val words = title.split(Regex("[^A-Za-z0-9]+")).filter { it.isNotBlank() }
            return when {
                words.size >= 2 -> "${words[0].first()}${words[1].first()}".uppercase()
                words.size == 1 -> words[0].take(2).uppercase()
                else -> "DS"
            }
        }

    val audioBadge: String
        get() = midiSynth.shortTag ?: soundCard.shortTag

    val ramDisplay: String
        get() {
            val parts = buildList {
                if (xms) add("XMS")
                if (ems) add("EMS")
            }
            val tag = if (parts.isEmpty()) "Conv." else parts.joinToString(" + ")
            return "$ramMB Mo · $tag"
        }

    val cyclesDisplay: String
        get() {
            val c = cpuCycles.trim().lowercase()
            return if (c.isEmpty() || c == "auto" || c == "max") "Auto (max)" else "$c cycles"
        }
}

data class AppSettings(
    val theme: AppThemeMode = AppThemeMode.DARK,
    val languageCode: String = "system",
    val dosRootPath: String = "/storage/emulated/0/DOS",
    val autoScanDosFolder: Boolean = true,
    val stylusHoverEnabled: Boolean = true,
    val stylusButtonRightClick: Boolean = true,
    val defaultShader: ShaderMode = ShaderMode.CRT_AUTO,
    val defaultSoundfontName: String = "",
    val autoCheckUpdates: Boolean = true
)
