package fr.stephan.mdosbox

import fr.stephan.mdosbox.core.AppUpdater
import fr.stephan.mdosbox.core.AudioLibraryManager
import fr.stephan.mdosbox.core.AutoConfigMatch
import fr.stephan.mdosbox.core.CPUCore
import fr.stephan.mdosbox.core.DOSDoctor
import fr.stephan.mdosbox.core.DOSExecutableInspector
import fr.stephan.mdosbox.core.WavRecorder
import fr.stephan.mdosbox.core.ExecutableFormat
import fr.stephan.mdosbox.core.GameDatabase
import fr.stephan.mdosbox.core.GameProfile
import fr.stephan.mdosbox.core.InputControlMode
import fr.stephan.mdosbox.core.MidiSynth
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.nio.file.Files

class CoreUnitTests {

    private fun assetsDir(): File {
        val candidates = listOf(
            File("src/main/assets"),
            File("app/src/main/assets")
        )
        return candidates.first { it.isDirectory }
    }

    private fun writeDosMz(file: File) {
        val bytes = ByteArray(128)
        bytes[0] = 0x4D // 'M'
        bytes[1] = 0x5A // 'Z'
        bytes[0x18] = 0x1E // reloc < 0x40 => pur DOS MZ
        file.writeBytes(bytes)
    }

    private fun writeWindowsPe(file: File) {
        val bytes = ByteArray(256)
        bytes[0] = 0x4D
        bytes[1] = 0x5A
        bytes[0x18] = 0x40
        bytes[0x3C] = 0x80.toByte()
        bytes[0x80] = 0x50 // 'P'
        bytes[0x81] = 0x45 // 'E'
        bytes[0x82] = 0x00
        bytes[0x83] = 0x00
        file.writeBytes(bytes)
    }

    private fun writeWindowsNe(file: File) {
        val bytes = ByteArray(256)
        bytes[0] = 0x4D
        bytes[1] = 0x5A
        bytes[0x18] = 0x40
        bytes[0x3C] = 0x80.toByte()
        bytes[0x80] = 0x4E // 'N'
        bytes[0x81] = 0x45 // 'E'
        file.writeBytes(bytes)
    }

    @Test
    fun inspectFormatsAndPrioritizeDosExecutable() {
        val tmp = Files.createTempDirectory("mdosbox-unit-exec").toFile()
        try {
            val dosExe = File(tmp, "GAME.EXE")
            val setupExe = File(tmp, "SETUP.EXE")
            val winPe = File(tmp, "LAUNCHER.EXE")
            val winNe = File(tmp, "WIN16.EXE")
            val comFile = File(tmp, "DEMO.COM")
            val batFile = File(tmp, "RUN.BAT")

            writeDosMz(dosExe)
            writeDosMz(setupExe)
            writeWindowsPe(winPe)
            writeWindowsNe(winNe)
            comFile.writeBytes(byteArrayOf(0xC3.toByte()))
            batFile.writeText("@echo off\r\n")

            assertEquals(ExecutableFormat.DOS_EXE, DOSExecutableInspector.inspect(dosExe))
            assertEquals(ExecutableFormat.WINDOWS_PE, DOSExecutableInspector.inspect(winPe))
            assertEquals(ExecutableFormat.WINDOWS_NE, DOSExecutableInspector.inspect(winNe))
            assertEquals(ExecutableFormat.DOS_COM, DOSExecutableInspector.inspect(comFile))
            assertEquals(ExecutableFormat.DOS_BAT, DOSExecutableInspector.inspect(batFile))

            val scanned = DOSExecutableInspector.scanFolder(tmp)
            assertEquals("GAME.EXE", scanned.first().relativePath)
            assertTrue(scanned.first().format.isDosCompatible)
            val peIndex = scanned.indexOfFirst { it.relativePath == "LAUNCHER.EXE" }
            val setupIndex = scanned.indexOfFirst { it.relativePath == "SETUP.EXE" }
            assertTrue(setupIndex < peIndex)
        } finally {
            tmp.deleteRecursively()
        }
    }

    @Test
    fun gameDatabaseMatchesDoomMonkeyAndDos4gw() {
        val json = File(assetsDir(), "game_profiles.json").readText()
        val db = GameDatabase.parseJson(json)
        assertTrue("La base doit contenir au moins 50 profils", db.count() >= 50)

        val doomDir = Files.createTempDirectory("mdosbox-doom2").toFile()
        val mi2Dir = Files.createTempDirectory("mdosbox-mi2").toFile()
        val dos4gwDir = Files.createTempDirectory("mdosbox-dos4gw").toFile()
        try {
            writeDosMz(File(doomDir, "DOOM2.EXE"))
            File(doomDir, "DOOM2.WAD").writeBytes(byteArrayOf(0x49, 0x57, 0x41, 0x44))
            val doomProfile = GameProfile(
                title = "Doom II Folder",
                path = doomDir.absolutePath,
                executable = "DOOM2.EXE"
            )
            val (doomUpdated, doomMatch) = db.applyAutoConfig(doomProfile, hasMt32Roms = false)
            assertTrue(doomMatch is AutoConfigMatch.Exact)
            assertEquals("DOOM II: Hell on Earth", doomUpdated.title)
            assertEquals(InputControlMode.GAMEPAD, doomUpdated.inputMode)

            writeDosMz(File(mi2Dir, "MONKEY2.EXE"))
            File(mi2Dir, "MONKEY2.000").writeBytes(byteArrayOf(1, 2, 3))
            val mi2Profile = GameProfile(
                title = "Monkey Island 2",
                path = mi2Dir.absolutePath,
                executable = "MONKEY2.EXE"
            )
            val (mi2Updated, mi2Match) = db.applyAutoConfig(mi2Profile, hasMt32Roms = false)
            assertTrue(mi2Match is AutoConfigMatch.Exact)
            assertTrue((mi2Match as AutoConfigMatch.Exact).mt32Fallback)
            assertEquals(MidiSynth.FLUIDSYNTH, mi2Updated.midiSynth)
            assertEquals(InputControlMode.STYLUS_DIRECT, mi2Updated.inputMode)

            writeDosMz(File(dos4gwDir, "MYGAME.EXE"))
            writeDosMz(File(dos4gwDir, "DOS4GW.EXE"))
            val genericProfile = GameProfile(
                title = "Unknown 32bit Game",
                path = dos4gwDir.absolutePath,
                executable = "MYGAME.EXE"
            )
            val (dos4gwUpdated, dos4gwMatch) = db.applyAutoConfig(genericProfile, hasMt32Roms = false)
            assertTrue(dos4gwMatch is AutoConfigMatch.EngineFamily)
            assertEquals(CPUCore.DYNAMIC, dos4gwUpdated.cpuCore)
            assertEquals(32, dos4gwUpdated.ramMB)
        } finally {
            doomDir.deleteRecursively()
            mi2Dir.deleteRecursively()
            dos4gwDir.deleteRecursively()
        }
    }

    @Test
    fun allFourLocalesHaveConsistentNonEmptyKeys() {
        val localesDir = File(assetsDir(), "locales")
        val langs = listOf("fr", "en", "es", "it")
        val keySets = mutableMapOf<String, Set<String>>()

        for (lang in langs) {
            val file = File(localesDir, "$lang.json")
            assertTrue("Fichier manquant : $lang.json", file.exists())
            val obj = JSONObject(file.readText())
            val keys = mutableSetOf<String>()
            val it = obj.keys()
            while (it.hasNext()) {
                val k = it.next()
                val v = obj.getString(k)
                assertFalse("Valeur vide pour $lang:$k", v.isBlank())
                keys.add(k)
            }
            keySets[lang] = keys
        }

        val frKeys = keySets["fr"]!!
        for (lang in listOf("en", "es", "it")) {
            assertEquals("Clés divergentes entre fr et $lang", frKeys, keySets[lang])
        }
    }

    @Test
    fun sierraResourceCfgRepairsMissingAudioDriversWithoutTouchingOriginal() {
        val tmp = Files.createTempDirectory("mdosbox-gk1").toFile()
        val profiles = Files.createTempDirectory("mdosbox-profiles").toFile()
        try {
            val originalCfg = """
                directory = \SIERRA\GKCD
                cmd       = GKCD
                mouseDrv  = none
                memoryDrv = none
            """.trimIndent()
            File(tmp, "RESOURCE.CFG").writeText(originalCfg)
            File(tmp, "VESA.DRV").writeBytes(byteArrayOf(0))
            File(tmp, "GENMIDI.DRV").writeBytes(byteArrayOf(0))
            File(tmp, "DACBLAST.DRV").writeBytes(byteArrayOf(0))

            val cfgDir = AudioLibraryManager.prepareSierraResourceCfgIfNeeded(
                gameFolder = tmp,
                executable = "SIERRA.EXE",
                midiAvailable = true,
                profilesDir = profiles,
                gameId = "gk1-test"
            )
            assertTrue("Un RESOURCE.CFG réparé doit être généré", cfgDir != null)
            val generated = File(cfgDir!!, "RESOURCE.CFG").readText()
            assertTrue(generated.contains("directory = ."))
            assertTrue(generated.contains("videoDrv = VESA.DRV"))
            assertTrue(generated.contains("soundDrv = GENMIDI.DRV"))
            assertTrue(generated.contains("audioDrv = DACBLAST.DRV"))
            // L'original n'a pas été modifié
            assertEquals(originalCfg, File(tmp, "RESOURCE.CFG").readText())
        } finally {
            tmp.deleteRecursively()
            profiles.deleteRecursively()
        }
    }

    @Test
    fun dosDoctorDetectsGusAndWavRecorderWritesValidHeader() {
        val tmp = Files.createTempDirectory("mdosbox-doc-wav").toFile()
        try {
            File(tmp, "ULTRASND").mkdirs()
            val report = DOSDoctor.diagnoseAndPrepare(tmp, "BLOOD.EXE", true, tmp, "blood", dryRun = true)
            assertTrue(report.enableGus)
            assertTrue(report.hasFixes)

            val wav = File(tmp, "ost_test.wav")
            val rec = WavRecorder(48000, 2)
            assertTrue(rec.start(wav))
            rec.writeSamples(shortArrayOf(100, -100, 200, -200), 4)
            val saved = rec.stop()
            assertTrue(saved != null && saved.exists())
            val bytes = wav.readBytes()
            assertEquals(44 + 8, bytes.size)
            assertEquals("RIFF", String(bytes.copyOfRange(0, 4)))
            assertEquals("WAVE", String(bytes.copyOfRange(8, 12)))
        } finally {
            tmp.deleteRecursively()
        }
    }

    @Test
    fun appUpdaterVersionComparison() {
        assertTrue(AppUpdater.isNewerVersion("1.1.0", "1.0.0"))
        assertTrue(AppUpdater.isNewerVersion("v1.2.0", "1.1.9"))
        assertTrue(!AppUpdater.isNewerVersion("1.1.0", "1.1.0"))
        assertTrue(!AppUpdater.isNewerVersion("1.0.9", "1.1.0"))
    }
}
