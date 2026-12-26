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

    /** Mode (1 ou 2) d'une image CD à secteurs bruts, reconnue à son motif de synchronisation. */
    private fun rawSectorMode(file: File): Int? = try {
        file.inputStream().use { input ->
            val h = ByteArray(16)
            if (input.read(h) != 16) null
            else if (h[0] != 0.toByte() || h[11] != 0.toByte() || (1..10).any { h[it] != 0xFF.toByte() }) null
            else h[15].toInt().takeIf { it == 1 || it == 2 }
        }
    } catch (_: Exception) {
        null
    }

    /**
     * .CUE d'une image brute : la piste de données, puis, s'il reste des secteurs sans
     * synchronisation, une piste audio (musique et voix CD).
     */
    private fun rawCue(bin: File, mode: Int): String {
        val total = bin.length() / 2352
        val dataEnd = java.io.RandomAccessFile(bin, "r").use { raf ->
            val h = ByteArray(12)
            var lo = 0L
            var hi = total - 1
            while (lo < hi) {
                val mid = (lo + hi + 1) / 2
                raf.seek(mid * 2352)
                raf.readFully(h)
                val isData = h[0] == 0.toByte() && h[11] == 0.toByte() && (1..10).all { h[it] == 0xFF.toByte() }
                if (isData) lo = mid else hi = mid - 1
            }
            lo + 1
        }
        var cue = "FILE \"${bin.absolutePath}\" BINARY\n  TRACK 01 MODE$mode/2352\n    INDEX 01 00:00:00\n"
        if (dataEnd < total) {
            cue += "  TRACK 02 AUDIO\n    INDEX 01 %02d:%02d:%02d\n".format(java.util.Locale.ROOT, dataEnd / 4500, dataEnd / 75 % 60, dataEnd % 75)
        }
        return cue
    }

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
        var cdImg = entries.firstOrNull {
            it.isFile && it.extension.lowercase() in setOf("cue", "iso", "gog")
        }
        var cdName = cdImg?.name
        if (cdImg == null) {
            // Image brute .BIN sans .CUE : on écrit le .CUE à part, sans toucher au jeu
            val bin = entries.firstOrNull { it.isFile && it.extension.equals("bin", ignoreCase = true) && rawSectorMode(it) != null }
            if (bin != null) {
                cdName = bin.name
                if (!dryRun) {
                    cdImg = File(profilesDir, "$gameId.cue").apply {
                        writeText(rawCue(bin, rawSectorMode(bin)!!))
                    }
                }
            }
        }
        if (cdName != null) {
            fixes.add("CD D:\\ ($cdName)")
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
