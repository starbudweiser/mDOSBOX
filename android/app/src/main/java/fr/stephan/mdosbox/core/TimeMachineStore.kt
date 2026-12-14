package fr.stephan.mdosbox.core

import android.graphics.Bitmap
import java.io.File
import java.io.FileOutputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

data class TimeMachineEntry(
    val id: String,
    val timestampMs: Long,
    val stateFile: File,
    val thumbFile: File,
    val isAuto: Boolean
) {
    fun formattedTime(): String {
        val fmt = SimpleDateFormat("HH:mm:ss", Locale.getDefault())
        return fmt.format(Date(timestampMs))
    }
}

/**
 * Pellicule visuelle anti-impasse (Time Machine) : conserve jusqu'à 12 instantanés
 * (.state + miniature .png) par jeu pour rembobiner en 1 tap.
 */
object TimeMachineStore {
    private const val MAX_ENTRIES = 12

    fun listEntries(dir: File): List<TimeMachineEntry> {
        if (!dir.isDirectory) return emptyList()
        val states = dir.listFiles { f -> f.isFile && f.extension.equals("state", ignoreCase = true) }
            ?.sortedByDescending { it.lastModified() }
            .orEmpty()
        return states.mapNotNull { st ->
            val base = st.nameWithoutExtension
            val thumb = File(dir, "$base.png")
            val isAuto = base.startsWith("auto_")
            val ts = base.substringAfterLast('_').toLongOrNull() ?: st.lastModified()
            TimeMachineEntry(
                id = base,
                timestampMs = ts,
                stateFile = st,
                thumbFile = thumb,
                isAuto = isAuto
            )
        }
    }

    fun captureSnapshot(
        dir: File,
        isAuto: Boolean,
        frameBitmap: Bitmap?,
        saveStateTo: (File) -> Boolean
    ): TimeMachineEntry? {
        dir.mkdirs()
        val ts = System.currentTimeMillis()
        val prefix = if (isAuto) "auto" else "manual"
        val base = "${prefix}_$ts"
        val stateFile = File(dir, "$base.state")
        if (!saveStateTo(stateFile)) {
            stateFile.delete()
            return null
        }
        val thumbFile = File(dir, "$base.png")
        if (frameBitmap != null) {
            try {
                FileOutputStream(thumbFile).use { out ->
                    frameBitmap.compress(Bitmap.CompressFormat.PNG, 90, out)
                }
            } catch (_: Exception) {
                thumbFile.delete()
            }
        }
        pruneOld(dir)
        return TimeMachineEntry(base, ts, stateFile, thumbFile, isAuto)
    }

    private fun pruneOld(dir: File) {
        val all = listEntries(dir)
        if (all.size <= MAX_ENTRIES) return
        for (old in all.drop(MAX_ENTRIES)) {
            old.stateFile.delete()
            old.thumbFile.delete()
        }
    }
}
