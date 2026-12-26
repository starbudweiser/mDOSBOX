package fr.stephan.mdosbox.core

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

class LibraryRepository(private val context: Context) {
    private val baseDir: File = File(context.filesDir, "mdosbox").apply { mkdirs() }
    private val libraryFile = File(baseDir, "library.json")
    private val settingsFile = File(baseDir, "settings.json")
    val systemDir: File = File(baseDir, "system").apply { mkdirs() }
    val savesDir: File = File(baseDir, "saves").apply { mkdirs() }
    val profilesDir: File = File(baseDir, "profiles").apply { mkdirs() }
    val notesDir: File = File(baseDir, "notes").apply { mkdirs() }
    val timeMachineRoot: File = File(baseDir, "timemachine").apply { mkdirs() }
    val ostDir: File = File(baseDir, "ost").apply { mkdirs() }

    fun noteImageFile(gameId: String): File = File(notesDir, "${gameId}_note.png")

    fun timeMachineDir(gameId: String): File = File(timeMachineRoot, gameId).apply { mkdirs() }

    fun defaultDosRootPath(): String {
        val candidates = listOf(
            "/storage/emulated/0/Games/MS-Dos",
            "/storage/emulated/0/Games/MS-DOS",
            "/storage/emulated/0/Games/DOS",
            "/storage/emulated/0/DOS"
        )
        return candidates.firstOrNull { File(it).isDirectory } ?: "/storage/emulated/0/DOS"
    }

    fun loadSettings(): AppSettings {
        val fallbackRoot = defaultDosRootPath()
        if (!settingsFile.exists()) return AppSettings(dosRootPath = fallbackRoot)
        return try {
            val o = JSONObject(settingsFile.readText())
            AppSettings(
                theme = AppThemeMode.fromKey(o.optString("theme", "dark")),
                languageCode = o.optString("languageCode", "system"),
                dosRootPath = o.optString("dosRootPath", fallbackRoot),
                autoScanDosFolder = o.optBoolean("autoScanDosFolder", true),
                stylusHoverEnabled = o.optBoolean("stylusHoverEnabled", true),
                stylusButtonRightClick = o.optBoolean("stylusButtonRightClick", true),
                defaultShader = ShaderMode.fromKey(o.optString("defaultShader", "crtAuto")),
                defaultSoundfontName = o.optString("defaultSoundfontName", ""),
                autoCheckUpdates = o.optBoolean("autoCheckUpdates", true)
            )
        } catch (_: Exception) {
            AppSettings(dosRootPath = fallbackRoot)
        }
    }

    fun saveSettings(s: AppSettings) {
        val o = JSONObject().apply {
            put("theme", s.theme.key)
            put("languageCode", s.languageCode)
            put("dosRootPath", s.dosRootPath)
            put("autoScanDosFolder", s.autoScanDosFolder)
            put("stylusHoverEnabled", s.stylusHoverEnabled)
            put("stylusButtonRightClick", s.stylusButtonRightClick)
            put("defaultShader", s.defaultShader.key)
            put("defaultSoundfontName", s.defaultSoundfontName)
            put("autoCheckUpdates", s.autoCheckUpdates)
        }
        settingsFile.writeText(o.toString(2))
    }

    /** Une seule fois : remplace un utilitaire ou un chargeur retenu à tort par le vrai lanceur. */
    fun repairExecutables() {
        val prefs = context.getSharedPreferences("repairs", Context.MODE_PRIVATE)
        if (prefs.getBoolean("exe3", false)) return
        val games = loadGames()
        val fixed = games.map { g ->
            val name = File(g.executable).name.lowercase()
            if (name != "pictview.exe" && name != "loader.exe" && name != "dos4gw.exe") return@map g
            val best = DOSExecutableInspector.scanFolder(File(g.path)).firstOrNull { it.format.isDosCompatible }
            if (best == null) g else g.copy(executable = best.relativePath)
        }
        // Dossier illisible (autorisation pas encore donnée) : on réessaiera
        if (games.any { !File(it.path).canRead() }) return
        if (fixed != games) saveGames(fixed)
        prefs.edit().putBoolean("exe3", true).apply()
    }

    fun loadGames(): List<GameProfile> {
        if (!libraryFile.exists()) return emptyList()
        return try {
            val arr = JSONArray(libraryFile.readText())
            buildList {
                for (i in 0 until arr.length()) {
                    val o = arr.getJSONObject(i)
                    add(
                        GameProfile(
                            id = o.optString("id"),
                            title = o.optString("title"),
                            studio = o.optString("studio", ""),
                            year = o.optInt("year", 1994),
                            genre = o.optString("genre", "DOS"),
                            color = PastelColor.fromKey(o.optString("color", "cyan")),
                            path = o.optString("path"),
                            executable = o.optString("executable", ""),
                            arguments = o.optString("arguments", ""),
                            shader = ShaderMode.fromKey(o.optString("shader", "crtAuto")),
                            aspect43 = o.optBoolean("aspect43", true),
                            soundCard = SoundCard.fromKey(o.optString("soundCard", "sb16")),
                            midiSynth = MidiSynth.fromKey(o.optString("midiSynth", "fluidsynth")),
                            volume = o.optInt("volume", 85),
                            cpuCore = CPUCore.fromKey(o.optString("cpuCore", "auto")),
                            cpuArch = CPUArch.fromKey(o.optString("cpuArch", "pentium")),
                            cpuCycles = o.optString("cpuCycles", "auto"),
                            ramMB = o.optInt("ramMB", 16),
                            xms = o.optBoolean("xms", true),
                            ems = o.optBoolean("ems", true),
                            inputMode = InputControlMode.fromKey(o.optString("inputMode", "stylus_direct")),
                            isFavorite = o.optBoolean("isFavorite", false),
                            playtimeSeconds = o.optInt("playtimeSeconds", 0),
                            lastPlayedAt = if (o.has("lastPlayedAt") && !o.isNull("lastPlayedAt")) o.getLong("lastPlayedAt") else null,
                            matchedDatabaseId = o.optString("matchedDatabaseId", "").ifBlank { null }
                        )
                    )
                }
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    fun saveGames(games: List<GameProfile>) {
        val arr = JSONArray()
        for (g in games) {
            arr.put(
                JSONObject().apply {
                    put("id", g.id)
                    put("title", g.title)
                    put("studio", g.studio)
                    put("year", g.year)
                    put("genre", g.genre)
                    put("color", g.color.key)
                    put("path", g.path)
                    put("executable", g.executable)
                    put("arguments", g.arguments)
                    put("shader", g.shader.key)
                    put("aspect43", g.aspect43)
                    put("soundCard", g.soundCard.key)
                    put("midiSynth", g.midiSynth.key)
                    put("volume", g.volume)
                    put("cpuCore", g.cpuCore.key)
                    put("cpuArch", g.cpuArch.key)
                    put("cpuCycles", g.cpuCycles)
                    put("ramMB", g.ramMB)
                    put("xms", g.xms)
                    put("ems", g.ems)
                    put("inputMode", g.inputMode.key)
                    put("isFavorite", g.isFavorite)
                    put("playtimeSeconds", g.playtimeSeconds)
                    if (g.lastPlayedAt != null) put("lastPlayedAt", g.lastPlayedAt)
                    if (g.matchedDatabaseId != null) put("matchedDatabaseId", g.matchedDatabaseId)
                }
            )
        }
        libraryFile.writeText(arr.toString(2))
    }

    fun hasMt32Roms(): Boolean {
        val names = systemDir.listFiles()?.map { it.name.uppercase() }?.toSet().orEmpty()
        return ("MT32_CONTROL.ROM" in names && "MT32_PCM.ROM" in names) ||
            ("CM32L_CONTROL.ROM" in names && "CM32L_PCM.ROM" in names)
    }

    fun ensureBundledSoundfont() {
        AudioLibraryManager.ensureBundledSoundfont(context, systemDir)
    }

    fun listSoundfonts(): List<File> {
        ensureBundledSoundfont()
        return systemDir.listFiles()
            ?.filter { it.extension.equals("sf2", ignoreCase = true) && it.length() > 1024 }
            ?.sortedBy { it.name.lowercase() }
            .orEmpty()
    }

    fun selectedSoundfont(preferredName: String = ""): File? {
        val all = listSoundfonts()
        if (all.isEmpty()) return null
        if (preferredName.isNotBlank()) {
            all.firstOrNull { it.name.equals(preferredName, ignoreCase = true) }?.let { return it }
        }
        return all.firstOrNull { it.name.equals("GeneralUser-GS.sf2", ignoreCase = true) }
            ?: all.firstOrNull { it.name.equals(AudioLibraryManager.BUNDLED_SF2, ignoreCase = true) }
            ?: all.first()
    }

    /**
     * Scanne le dossier DOS racine (ex. /storage/emulated/0/DOS) pour découvrir
     * automatiquement les dossiers de jeux MS-DOS et les archives .ZIP.
     */
    fun scanDosRoot(rootPath: String, existing: List<GameProfile>, db: GameDatabase): List<GameProfile> {
        return scanDosRootProgressive(rootPath, existing, db, onProgress = {}, onGameFound = {})
    }

    /**
     * Variante progressive temps réel : notifie chaque dossier analysé et chaque jeu découvert
     * immédiatement pour permettre le rafraîchissement en direct de l'interface.
     */
    fun scanDosRootProgressive(
        rootPath: String,
        existing: List<GameProfile>,
        db: GameDatabase,
        onProgress: (String) -> Unit,
        onGameFound: (GameProfile) -> Unit
    ): List<GameProfile> {
        val root = File(rootPath)
        if (!root.exists() || !root.isDirectory) return existing
        val knownPaths = existing.map { it.path }.toMutableSet()
        val updated = existing.toMutableList()
        val hasMt32 = hasMt32Roms()

        val entries = root.listFiles()?.sortedBy { it.name.lowercase() } ?: return existing
        for (item in entries) {
            if (item.name.startsWith(".") || item.name.startsWith("_")) continue
            if (item.absolutePath in knownPaths) continue
            onProgress(item.name)

            if (item.isFile && item.extension.equals("zip", ignoreCase = true)) {
                val base = GameProfile(title = item.nameWithoutExtension, path = item.absolutePath)
                val (configured, _) = db.applyAutoConfig(base, hasMt32)
                updated.add(configured)
                knownPaths.add(item.absolutePath)
                onGameFound(configured)
            } else if (item.isDirectory) {
                val scanned = DOSExecutableInspector.scanFolder(item)
                val dosExecs = scanned.filter { it.format.isDosCompatible }
                if (dosExecs.isEmpty()) continue
                val base = GameProfile(
                    title = item.name,
                    path = item.absolutePath,
                    executable = dosExecs.first().relativePath
                )
                val (configured, _) = db.applyAutoConfig(base, hasMt32)
                updated.add(configured)
                knownPaths.add(item.absolutePath)
                onGameFound(configured)
            }
        }
        return updated
    }

    /** Jeux situés sous [rootPath] dont le dossier ou le ZIP a disparu. Vide si la racine est illisible. */
    fun missingGames(rootPath: String, existing: List<GameProfile>): List<GameProfile> {
        val root = File(rootPath)
        if (root.listFiles() == null) return emptyList()
        val prefix = root.absolutePath.trimEnd('/') + "/"
        return existing.filter { it.path.startsWith(prefix) && !File(it.path).exists() }
    }

    fun stateFile(gameId: String, slot: Int = 1): File = File(savesDir, "${gameId}_slot${slot}.state")

    /**
     * Prépare le fichier à passer à DOSBox Pure (`retro_load_game`).
     * Pour un .ZIP : passé directement. Pour un dossier : crée un .conf autoexec propre.
     */
    fun prepareLaunchTarget(game: GameProfile): File {
        val src = File(game.path)
        if (src.isFile && src.extension.equals("zip", ignoreCase = true)) {
            return src
        }
        val midiAvailable = game.midiSynth != MidiSynth.NONE && (
            (game.midiSynth == MidiSynth.MT32 && hasMt32Roms()) ||
                listSoundfonts().isNotEmpty()
            )
        val doctor = DOSDoctor.diagnoseAndPrepare(
            gameFolder = src,
            executable = game.executable,
            midiAvailable = midiAvailable,
            profilesDir = profilesDir,
            gameId = game.id,
            dryRun = false
        )
        val enableGus = game.soundCard == SoundCard.GUS || doctor.enableGus
        val conf = File(profilesDir, "${game.id}.conf")
        val sb = StringBuilder()
        sb.appendLine("# Généré par mDOSBOX Android pour ${game.title}")
        sb.appendLine("[dosbox]")
        sb.appendLine("memsize=${game.ramMB.coerceIn(1, 64)}")
        sb.appendLine("[dos]")
        sb.appendLine("xms=${game.xms}")
        sb.appendLine("ems=${game.ems}")
        sb.appendLine("[sblaster]")
        sb.appendLine("sbtype=${game.soundCard.pureValue}")
        sb.appendLine("sbbase=220")
        sb.appendLine("irq=7")
        sb.appendLine("dma=1")
        sb.appendLine("hdma=5")
        if (enableGus) {
            sb.appendLine("[gus]")
            sb.appendLine("gus=true")
            sb.appendLine("gusbase=240")
            sb.appendLine("gusirq=5")
            sb.appendLine("gusdma=3")
            sb.appendLine("ultradir=C:\\ULTRASND")
        }
        val sierraCfgDir = doctor.sierraCfgDir

        sb.appendLine("[autoexec]")
        sb.appendLine("@echo off")
        sb.appendLine("mount c \"${src.absolutePath}\"")
        val cdImage = doctor.cdImageFile
        if (cdImage != null) {
            sb.appendLine("imgmount d \"${cdImage.absolutePath}\" -t iso")
        }
        if (sierraCfgDir != null) {
            sb.appendLine("mount e \"${sierraCfgDir.absolutePath}\"")
        }
        sb.appendLine("c:")
        if (enableGus) {
            sb.appendLine("set ULTRASND=240,3,3,5,5")
            sb.appendLine("set ULTRADIR=C:\\ULTRASND")
        }
        val rawExe = game.executable.trim().replace('\\', '/')
        if (rawExe.isNotEmpty()) {
            val parts = rawExe.split('/').filter { it.isNotEmpty() }
            val fileName = if (parts.size > 1) {
                val sub = parts.dropLast(1).joinToString("\\")
                sb.appendLine(if (sub.contains(' ')) "cd \"$sub\"" else "cd $sub")
                parts.last()
            } else {
                rawExe
            }
            val prefix = if (fileName.lowercase().endsWith(".bat")) "call " else ""
            val args = game.arguments.trim().ifEmpty {
                if (sierraCfgDir != null) "E:\\RESOURCE.CFG" else ""
            }
            if (args.isEmpty()) sb.appendLine("$prefix$fileName")
            else sb.appendLine("$prefix$fileName $args")
        }
        conf.writeText(sb.toString())
        return conf
    }
}
