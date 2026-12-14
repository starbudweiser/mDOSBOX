package fr.stephan.mdosbox.core

import android.content.Context
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL

data class SoundfontPack(
    val id: String,
    val fileName: String,
    val title: String,
    val sizeLabel: String,
    val descKey: String,
    val downloadUrl: String,
    val bundled: Boolean = false
)

object AudioLibraryManager {
    const val BUNDLED_SF2 = "TimGM6mb.sf2"

    val catalog: List<SoundfontPack> = listOf(
        SoundfontPack(
            id = "timgm6mb",
            fileName = BUNDLED_SF2,
            title = "TimGM6mb (GM)",
            sizeLabel = "5,7 Mo",
            descKey = "and.audio.pack.timgm",
            downloadUrl = "https://raw.githubusercontent.com/craffel/pretty-midi/main/pretty_midi/TimGM6mb.sf2",
            bundled = true
        ),
        SoundfontPack(
            id = "generaluser_gs",
            fileName = "GeneralUser-GS.sf2",
            title = "GeneralUser GS (SC-55)",
            sizeLabel = "31 Mo",
            descKey = "and.audio.pack.generaluser",
            downloadUrl = "https://raw.githubusercontent.com/mrbumpy409/GeneralUser-GS/main/GeneralUser-GS.sf2"
        ),
        SoundfontPack(
            id = "fluidr3_gm",
            fileName = "FluidR3_GM.sf2",
            title = "FluidR3 GM (Symphonique)",
            sizeLabel = "141 Mo",
            descKey = "and.audio.pack.fluidr3",
            downloadUrl = "https://raw.githubusercontent.com/urish/cinto/master/media/FluidR3%20GM.sf2"
        )
    )

    fun ensureBundledSoundfont(context: Context, systemDir: File) {
        systemDir.mkdirs()
        val dest = File(systemDir, BUNDLED_SF2)
        if (dest.exists() && isValidSoundfont(dest)) return
        val tmp = File(systemDir, "$BUNDLED_SF2.part")
        try {
            context.assets.open("soundfonts/$BUNDLED_SF2").use { input ->
                FileOutputStream(tmp).use { output ->
                    input.copyTo(output, bufferSize = 32 * 1024)
                }
            }
            if (isValidSoundfont(tmp)) {
                if (dest.exists()) dest.delete()
                tmp.renameTo(dest)
            } else {
                tmp.delete()
            }
        } catch (_: Exception) {
            tmp.delete()
        }
    }

    fun isInstalled(pack: SoundfontPack, systemDir: File): Boolean {
        val f = File(systemDir, pack.fileName)
        return f.exists() && f.length() > 1024
    }

    fun downloadPack(
        pack: SoundfontPack,
        systemDir: File,
        onProgress: (Int) -> Unit
    ): Result<File> {
        systemDir.mkdirs()
        val dest = File(systemDir, pack.fileName)
        val tmp = File(systemDir, "${pack.fileName}.part")
        var conn: HttpURLConnection? = null
        return try {
            val url = URL(pack.downloadUrl)
            require(url.protocol.equals("https", ignoreCase = true)) { "HTTPS requis" }
            conn = (url.openConnection() as HttpURLConnection).apply {
                connectTimeout = 15_000
                readTimeout = 30_000
                instanceFollowRedirects = true
                setRequestProperty("User-Agent", "mDOSBOX-Android/1.0")
            }
            val code = conn.responseCode
            if (code !in 200..299) {
                throw IllegalStateException("HTTP $code")
            }
            val total = conn.contentLengthLong
            var readTotal = 0L
            conn.inputStream.use { input ->
                FileOutputStream(tmp).use { output ->
                    val buf = ByteArray(32 * 1024)
                    var lastPct = -1
                    while (true) {
                        val n = input.read(buf)
                        if (n <= 0) break
                        output.write(buf, 0, n)
                        readTotal += n
                        if (total > 0) {
                            val pct = ((readTotal * 100L) / total).toInt().coerceIn(0, 100)
                            if (pct != lastPct) {
                                lastPct = pct
                                onProgress(pct)
                            }
                        }
                    }
                }
            }
            if (!isValidSoundfont(tmp)) {
                tmp.delete()
                throw IllegalStateException("Fichier SF2 invalide")
            }
            if (dest.exists()) dest.delete()
            if (!tmp.renameTo(dest)) {
                tmp.copyTo(dest, overwrite = true)
                tmp.delete()
            }
            onProgress(100)
            Result.success(dest)
        } catch (e: Exception) {
            tmp.delete()
            Result.failure(e)
        } finally {
            conn?.disconnect()
        }
    }

    fun isValidSoundfont(file: File): Boolean {
        if (!file.exists() || file.length() < 16) return false
        return try {
            val hdr = ByteArray(12)
            file.inputStream().use { it.read(hdr) }
            hdr[0] == 'R'.code.toByte() && hdr[1] == 'I'.code.toByte() &&
                hdr[2] == 'F'.code.toByte() && hdr[3] == 'F'.code.toByte() &&
                hdr[8] == 's'.code.toByte() && hdr[9] == 'f'.code.toByte() &&
                hdr[10] == 'b'.code.toByte() && hdr[11] == 'k'.code.toByte()
        } catch (_: Exception) {
            false
        }
    }

    /**
     * Pour les jeux Sierra SCI (Gabriel Knight, Police Quest IV, Space Quest 6, etc.) :
     * si RESOURCE.CFG est incomplet (soundDrv / audioDrv / videoDrv manquant ou vide, ou chemin absolu cassé),
     * génère une copie complétée isolée dans profilesDir sans modifier les fichiers originaux du jeu.
     * Retourne le dossier contenant RESOURCE.CFG à monter sur E: (lancé via `SIERRA.EXE E:\RESOURCE.CFG`).
     */
    fun prepareSierraResourceCfgIfNeeded(
        gameFolder: File,
        executable: String,
        midiAvailable: Boolean,
        profilesDir: File,
        gameId: String
    ): File? {
        if (!gameFolder.isDirectory) return null
        val exeBase = File(executable.replace('\\', '/')).name.uppercase()
        if (exeBase != "SIERRA.EXE" && exeBase != "SCIV.EXE" && exeBase != "SCIDHUV.EXE") return null

        val files = gameFolder.listFiles() ?: return null
        val byUpper = files.associateBy { it.name.uppercase() }
        val resFile = byUpper["RESOURCE.CFG"] ?: return null

        val rawLines = try {
            resFile.readLines()
        } catch (_: Exception) {
            return null
        }

        val parsed = linkedMapOf<String, String>()
        val keyOrder = mutableListOf<String>()
        for (line in rawLines) {
            val trimmed = line.trim()
            if (trimmed.isEmpty() || trimmed.startsWith("#") || trimmed.startsWith(";")) continue
            val idx = trimmed.indexOf('=')
            if (idx <= 0) continue
            val key = trimmed.substring(0, idx).trim()
            val value = trimmed.substring(idx + 1).trim()
            val lower = key.lowercase()
            if (lower !in parsed) keyOrder.add(key)
            parsed[lower] = value
        }

        val hasSound = !parsed["sounddrv"].isNullOrBlank()
        val hasAudio = !parsed["audiodrv"].isNullOrBlank()
        val hasVideo = !parsed["videodrv"].isNullOrBlank()
        val dirVal = parsed["directory"].orEmpty()
        val brokenDir = dirVal.startsWith("\\") || dirVal.contains(":")
        if (hasSound && hasAudio && hasVideo && !brokenDir) {
            return null
        }

        fun pickDriver(candidates: List<String>): String? =
            candidates.firstOrNull { it.uppercase() in byUpper }?.let { byUpper[it.uppercase()]!!.name }

        val videoDrv = pickDriver(listOf("VESA.DRV", "VGA.DRV", "VGA320.DRV"))
        val soundDrv = if (midiAvailable) {
            pickDriver(listOf("GENMIDI.DRV", "SBPRO.DRV", "ADL.DRV", "SADL.DRV"))
        } else {
            pickDriver(listOf("ADL.DRV", "SBPRO.DRV", "GENMIDI.DRV", "SADL.DRV"))
        }
        val audioDrv = pickDriver(listOf("DACBLAST.DRV", "DACPRO16.DRV", "DACPRO.DRV"))

        val outLines = mutableListOf<String>()
        val writtenKeys = mutableSetOf<String>()
        for (origKey in keyOrder) {
            val low = origKey.lowercase()
            var value = parsed[low].orEmpty()
            if (low == "directory" && brokenDir) {
                value = "."
            } else if (low == "videodrv" && value.isBlank() && videoDrv != null) {
                value = videoDrv
            } else if (low == "sounddrv" && value.isBlank() && soundDrv != null) {
                value = soundDrv
            } else if (low == "audiodrv" && value.isBlank() && audioDrv != null) {
                value = audioDrv
            }
            outLines.add("$origKey = $value")
            writtenKeys.add(low)
        }

        if ("videodrv" !in writtenKeys && videoDrv != null) outLines.add("videoDrv = $videoDrv")
        if ("sounddrv" !in writtenKeys && soundDrv != null) outLines.add("soundDrv = $soundDrv")
        if ("audiodrv" !in writtenKeys && audioDrv != null) outLines.add("audioDrv = $audioDrv")
        if ("joydrv" !in writtenKeys) outLines.add("joyDrv = NO")
        if ("audiosize" !in writtenKeys) outLines.add("audioSize = 32k")
        if ("patchdir" !in writtenKeys) outLines.add("patchDir = .\\")

        val safeId = gameId.replace(Regex("[^a-zA-Z0-9]"), "").take(8).ifEmpty { "sierra" }
        val cfgDir = File(profilesDir, "sierra_$safeId").apply { mkdirs() }
        File(cfgDir, "RESOURCE.CFG").writeText(outLines.joinToString("\r\n") + "\r\n")
        return cfgDir
    }
}
