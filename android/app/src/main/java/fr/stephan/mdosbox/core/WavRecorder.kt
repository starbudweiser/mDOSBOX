package fr.stephan.mdosbox.core

import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Enregistreur WAV PCM16 stéréo temps réel (thread-safe) pour capturer l'OST d'un jeu DOS
 * directement depuis le flux audio de DOSBox Pure.
 */
class WavRecorder(private val sampleRate: Int = 48000, private val channels: Int = 2) {
    private val lock = Any()
    private var raf: RandomAccessFile? = null
    private var outFile: File? = null
    private var dataBytesWritten: Long = 0
    @Volatile var isRecording: Boolean = false
        private set

    fun start(targetFile: File): Boolean = synchronized(lock) {
        if (isRecording) return false
        return try {
            targetFile.parentFile?.mkdirs()
            val f = RandomAccessFile(targetFile, "rw")
            f.setLength(0)
            f.write(ByteArray(44)) // en-tête réservé, rempli à l'arrêt
            raf = f
            outFile = targetFile
            dataBytesWritten = 0
            isRecording = true
            true
        } catch (_: Exception) {
            false
        }
    }

    fun writeSamples(samples: ShortArray, count: Int) {
        if (!isRecording || count <= 0) return
        synchronized(lock) {
            val f = raf ?: return
            try {
                val bb = ByteBuffer.allocate(count * 2).order(ByteOrder.LITTLE_ENDIAN)
                for (i in 0 until count) bb.putShort(samples[i])
                f.write(bb.array())
                dataBytesWritten += count * 2L
            } catch (_: Exception) {
                stop()
            }
        }
    }

    fun stop(): File? = synchronized(lock) {
        if (!isRecording) return null
        isRecording = false
        val f = raf
        val file = outFile
        raf = null
        outFile = null
        if (f != null) {
            try {
                val byteRate = sampleRate * channels * 2
                val blockAlign = channels * 2
                val hdr = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN).apply {
                    put("RIFF".toByteArray(Charsets.US_ASCII))
                    putInt((36L + dataBytesWritten).toInt())
                    put("WAVE".toByteArray(Charsets.US_ASCII))
                    put("fmt ".toByteArray(Charsets.US_ASCII))
                    putInt(16)
                    putShort(1) // PCM
                    putShort(channels.toShort())
                    putInt(sampleRate)
                    putInt(byteRate)
                    putShort(blockAlign.toShort())
                    putShort(16)
                    put("data".toByteArray(Charsets.US_ASCII))
                    putInt(dataBytesWritten.toInt())
                }
                f.seek(0)
                f.write(hdr.array())
                f.close()
            } catch (_: Exception) {
                try { f.close() } catch (_: Exception) {}
            }
        }
        return file
    }
}
