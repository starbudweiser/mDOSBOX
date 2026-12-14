package fr.stephan.mdosbox.core

import java.io.File

data class DOSDoctorReport(
    val fixes: List<String>,
    val enableGus: Boolean = false,
    val sierraCfgDir: File? = null,
    val cdImageFile: File? = null
) {
    val hasFixes: Boolean get() = fixes.isNotEmpty()
    val summary: String get() = fixes.joinToString(" · ")
}

/**
 * Docteur DOS non-destructif : analyse le dossier du jeu avant lancement
 * et prépare les correctifs isolés (Sierra SCI RESOURCE.CFG, Gravis Ultrasound ULTRASND,
 * Build Engine, Doom/Heretic/Hexen, image CD ISO/CUE) sans jamais modifier les fichiers originaux.
 */
object DOSDoctor {

    fun diagnoseAndPrepare(
        gameFolder: File,
        executable: String,
        midiAvailable: Boolean,
        profilesDir: File,
        gameId: String,
        dryRun: Boolean = false
    ): DOSDoctorReport {
        if (!gameFolder.isDirectory) return DOSDoctorReport(emptyList())

        val entries = gameFolder.listFiles() ?: return DOSDoctorReport(emptyList())
        val byUpper = entries.associateBy { it.name.uppercase() }
        val fixes = mutableListOf<String>()

        // 1. Gravis Ultrasound (ULTRASND) — Blood, Redneck Rampage, Carmageddon, etc.
        val hasUltrasnd = entries.any { it.isDirectory && it.name.equals("ULTRASND", ignoreCase = true) }
        var enableGus = hasUltrasnd
        if (hasUltrasnd) {
            fixes.add("GUS IRQ 5 (ULTRASND)")
        }

        // 2. Build Engine (*.CFG avec FXDevice = 9 => GUS)
        val buildCfgs = listOf("BLOOD.CFG", "REDNECK.CFG", "DUKE3D.CFG", "SW.CFG")
        for (cfgName in buildCfgs) {
            val f = byUpper[cfgName] ?: continue
            val txt = try { f.readText() } catch (_: Exception) { continue }
            if (txt.contains("FXDevice = 9", ignoreCase = true) || txt.contains("MusicDevice = 9", ignoreCase = true)) {
                enableGus = true
                if ("GUS IRQ 5 (ULTRASND)" !in fixes) fixes.add("Build Engine GUS")
            }
        }

        // 3. Sierra SCI (Gabriel Knight, Police Quest IV, Space Quest 6, King's Quest VI...)
        var sierraCfgDir: File? = null
        if ("RESOURCE.CFG" in byUpper) {
            val resFile = byUpper["RESOURCE.CFG"]!!
            val txt = try { resFile.readText() } catch (_: Exception) { "" }
            val needsRepair = !txt.contains("soundDrv", ignoreCase = true) ||
                !txt.contains("audioDrv", ignoreCase = true) ||
                !txt.contains("videoDrv", ignoreCase = true) ||
                Regex("directory\\s*=\\s*[\\\\A-Za-z]:", RegexOption.IGNORE_CASE).containsMatchIn(txt) ||
                Regex("directory\\s*=\\s*\\\\", RegexOption.IGNORE_CASE).containsMatchIn(txt)
            if (needsRepair) {
                fixes.add(if (midiAvailable) "Sierra SCI (GENMIDI + DAC)" else "Sierra SCI (AdLib + DAC)")
                if (!dryRun) {
                    sierraCfgDir = AudioLibraryManager.prepareSierraResourceCfgIfNeeded(
                        gameFolder = gameFolder,
                        executable = executable,
                        midiAvailable = midiAvailable,
                        profilesDir = profilesDir,
                        gameId = gameId
                    )
                }
            }
        }

        // 4. Image CD-ROM (ISO / CUE / GOG)
        val cdImg = entries.firstOrNull {
            it.isFile && it.extension.lowercase() in setOf("cue", "iso", "gog")
        }
        if (cdImg != null) {
            fixes.add("CD D:\\ (${cdImg.name})")
        }

        // 5. Doom / Heretic / Hexen (détection WAD + SB16/GM)
        if (entries.any { it.isFile && it.extension.equals("wad", ignoreCase = true) } &&
            ("DEFAULT.CFG" in byUpper || "HEXEN.CFG" in byUpper)) {
            fixes.add("id Tech 1 Audio")
        }

        return DOSDoctorReport(
            fixes = fixes,
            enableGus = enableGus,
            sierraCfgDir = sierraCfgDir,
            cdImageFile = cdImg
        )
    }
}
