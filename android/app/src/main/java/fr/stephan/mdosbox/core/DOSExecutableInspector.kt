package fr.stephan.mdosbox.core

import java.io.File
import java.io.RandomAccessFile

enum class ExecutableFormat {
    DOS_COM, DOS_BAT, DOS_EXE, WINDOWS_PE, WINDOWS_NE, UNKNOWN;

    val isDosCompatible: Boolean
        get() = this == DOS_COM || this == DOS_BAT || this == DOS_EXE
}

data class ScannedExecutable(
    val relativePath: String,
    val format: ExecutableFormat
)

object DOSExecutableInspector {
    private val ignoredDirs = setOf("dosbox", "dosbox-0.74", "dosbox-staging", "__macosx", "_commonredist", "redist", "directx")
    private val secondaryNames = setOf(
        "setup.exe", "setup.bat", "install.exe", "install.com", "install.bat",
        "setsound.exe", "sndsetup.exe", "sound.exe", "config.exe", "options.exe",
        "dos4gw.exe", "dos32a.exe", "uninst.exe", "uninstall.exe", "unins000.exe",
        "readme.bat", "lisezmoi.bat", "walkthru.bat", "sqcheck.bat",
        "dm.exe", "sersetup.exe", "ipxsetup.exe", "dwango.exe", "dwango.bat",
        "commit.exe", "setmain.exe", "tl.exe", "style.exe", "gravutil.exe",
        "allboot.exe", "bootmkr.exe", "cdplay.exe", "setmuse.exe", "imuse.exe",
        "helpme.exe", "dmod.exe", "eregcard.exe", "pcxview.exe", "vlist.exe",
        "dn2help.exe", "dn2hint.exe", "auddcomp.exe", "dcompaud.exe",
        "icreds.exe", "outro.exe", "visbios.com",
        "bootdisk.exe", "vesatest.exe", "gkcheck.bat", "intro.exe",
        "rdhelp.exe", "rampage.exe", "pictview.exe"
    )
    // Extenseurs DOS : inutilisables seuls, jamais proposés
    private val extenders = setOf("dos4gw.exe", "dos32a.exe", "cwsdpmi.exe")
    // Scripts de lancement écrits pour le jeu : prioritaires sur les .EXE
    private val launcherNames = setOf("go.bat")

    fun inspect(file: File): ExecutableFormat {
        val ext = file.extension.lowercase()
        if (ext == "com") return ExecutableFormat.DOS_COM
        if (ext == "bat") return ExecutableFormat.DOS_BAT
        if (ext != "exe") return ExecutableFormat.UNKNOWN

        return try {
            RandomAccessFile(file, "r").use { raf ->
                if (raf.length() < 2) return ExecutableFormat.UNKNOWN
                val header = ByteArray(minOf(64, raf.length().toInt()))
                raf.readFully(header)
                val b0 = header[0].toInt() and 0xFF
                val b1 = header[1].toInt() and 0xFF
                val isMZ = (b0 == 0x4D && b1 == 0x5A) || (b0 == 0x5A && b1 == 0x4D)
                if (!isMZ) return ExecutableFormat.UNKNOWN

                if (header.size >= 64) {
                    val reloc = (header[0x18].toInt() and 0xFF) or ((header[0x19].toInt() and 0xFF) shl 8)
                    if (reloc >= 0x40) {
                        val peOff = ((header[0x3C].toInt() and 0xFF).toLong()) or
                            ((header[0x3D].toInt() and 0xFF).toLong() shl 8) or
                            ((header[0x3E].toInt() and 0xFF).toLong() shl 16) or
                            ((header[0x3F].toInt() and 0xFF).toLong() shl 24)
                        if (peOff in 64 until (16L * 1024L * 1024L) && peOff + 4 <= raf.length()) {
                            raf.seek(peOff)
                            val sig = ByteArray(4)
                            raf.readFully(sig)
                            if (sig[0] == 0x50.toByte() && sig[1] == 0x45.toByte() && sig[2] == 0.toByte() && sig[3] == 0.toByte()) {
                                return ExecutableFormat.WINDOWS_PE
                            }
                            if (sig[0] == 0x4E.toByte() && sig[1] == 0x45.toByte()) {
                                return ExecutableFormat.WINDOWS_NE
                            }
                        }
                    }
                }
                ExecutableFormat.DOS_EXE
            }
        } catch (_: Exception) {
            ExecutableFormat.UNKNOWN
        }
    }

    fun scanFolder(root: File): List<ScannedExecutable> {
        if (!root.exists() || !root.isDirectory) return emptyList()
        val found = mutableListOf<ScannedExecutable>()
        fun walk(dir: File, prefix: String, depth: Int) {
            if (depth > 2) return
            val entries = dir.listFiles() ?: return
            for (item in entries) {
                if (item.name.startsWith(".")) continue
                val rel = if (prefix.isEmpty()) item.name else "$prefix/${item.name}"
                if (item.isDirectory) {
                    val low = item.name.lowercase()
                    if (depth < 2 && low !in ignoredDirs && !low.startsWith("dosbox")) {
                        walk(item, rel, depth + 1)
                    }
                } else {
                    val ext = item.extension.lowercase()
                    if ((ext == "exe" || ext == "com" || ext == "bat") && item.name.lowercase() !in extenders) {
                        found.add(ScannedExecutable(rel, inspect(item)))
                    }
                }
            }
        }
        walk(root, "", 0)

        return found.sortedWith(
            compareByDescending<ScannedExecutable> { it.format.isDosCompatible }
                .thenBy { it.relativePath.count { ch -> ch == '/' } }
                .thenBy { File(it.relativePath).name.lowercase() in secondaryNames }
                .thenByDescending { File(it.relativePath).name.lowercase() in launcherNames }
                .thenByDescending { it.relativePath.lowercase().endsWith(".exe") }
                .thenBy { it.relativePath.lowercase() }
        )
    }
}
