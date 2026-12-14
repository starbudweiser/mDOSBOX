package fr.stephan.mdosbox.core

import android.content.Context
import org.json.JSONArray
import java.io.File
import java.text.Normalizer

data class GameDatabaseEntry(
    val id: String,
    val title: String,
    val studio: String,
    val year: Int,
    val genre: String,
    val color: PastelColor,
    val executables: List<String>,
    val markerFiles: List<String>,
    val aliases: List<String>,
    val shader: ShaderMode,
    val soundCard: SoundCard,
    val midiSynth: MidiSynth,
    val cpuCore: CPUCore,
    val cpuArch: CPUArch,
    val cpuCycles: String,
    val ramMB: Int,
    val xms: Boolean,
    val ems: Boolean,
    val recommendedArgs: String
)

sealed class AutoConfigMatch {
    data class Exact(val entry: GameDatabaseEntry, val mt32Fallback: Boolean) : AutoConfigMatch()
    data class EngineFamily(val name: String, val mt32Fallback: Boolean) : AutoConfigMatch()
    data object GenericBalanced : AutoConfigMatch()
}

class GameDatabase(private val entries: List<GameDatabaseEntry>) {

    fun count(): Int = entries.size

    fun applyAutoConfig(profile: GameProfile, hasMt32Roms: Boolean): Pair<GameProfile, AutoConfigMatch> {
        val folder = File(profile.path)
        val folderName = normalize(folder.nameWithoutExtension.ifEmpty { folder.name })
        val titleNorm = normalize(profile.title)
        val exeBase = File(profile.executable).name.uppercase()

        if (folder.isDirectory && profile.executable.isNotBlank()) {
            val f = File(folder, profile.executable)
            if (f.exists() && DOSExecutableInspector.inspect(f) == ExecutableFormat.WINDOWS_PE) {
                return profile to AutoConfigMatch.GenericBalanced
            }
        }

        val relFiles = if (folder.isDirectory) collectRelativeFiles(folder, 2) else emptyList()
        val upperFiles = relFiles.map { it.uppercase() }.toSet()
        val upperBases = relFiles.map { File(it).name.uppercase() }.toSet()

        var best: GameDatabaseEntry? = null
        var bestScore = 0

        for (e in entries) {
            var score = 0
            for (m in e.markerFiles) {
                val mu = m.uppercase()
                if (mu in upperFiles || mu in upperBases) score += 55
            }
            for (ex in e.executables) {
                val eu = ex.uppercase()
                if (exeBase.isNotEmpty() && exeBase == eu) score += 45
                else if (eu in upperBases) score += 35
            }
            val eTitle = normalize(e.title)
            if (titleNorm.isNotEmpty() && (titleNorm == eTitle || e.aliases.any { normalize(it) == titleNorm })) {
                score += 40
            } else if (folderName.isNotEmpty() && (folderName == eTitle || e.aliases.any { normalize(it) == folderName })) {
                score += 35
            } else {
                for (a in e.aliases) {
                    val na = normalize(a)
                    if (na.length >= 4 && (titleNorm.contains(na) || folderName.contains(na))) {
                        score += 18
                        break
                    }
                }
            }
            if (score > bestScore) {
                bestScore = score
                best = e
            }
        }

        if (best != null && bestScore >= 35) {
            val mt32Fallback = best.midiSynth == MidiSynth.MT32 && !hasMt32Roms
            val midi = if (mt32Fallback) MidiSynth.FLUIDSYNTH else best.midiSynth
            val matchedExe = if (folder.isDirectory) findActualExe(folder, best.executables) ?: profile.executable else profile.executable
            val preferredInput = when (best.genre.lowercase()) {
                "aventure", "stratégie", "gestion", "réflexion", "tactique" -> InputControlMode.STYLUS_DIRECT
                else -> InputControlMode.GAMEPAD
            }
            val updated = profile.copy(
                title = best.title,
                studio = best.studio,
                year = best.year,
                genre = best.genre,
                color = best.color,
                executable = matchedExe,
                arguments = if (profile.arguments.isBlank()) best.recommendedArgs else profile.arguments,
                shader = best.shader,
                soundCard = best.soundCard,
                midiSynth = midi,
                cpuCore = best.cpuCore,
                cpuArch = best.cpuArch,
                cpuCycles = best.cpuCycles,
                ramMB = best.ramMB,
                xms = best.xms,
                ems = best.ems,
                inputMode = preferredInput,
                matchedDatabaseId = best.id
            )
            return updated to AutoConfigMatch.Exact(best, mt32Fallback)
        }

        if (upperBases.any { it.endsWith(".WAD") }) {
            return profile.copy(
                soundCard = SoundCard.SB16, midiSynth = MidiSynth.FLUIDSYNTH,
                cpuCore = CPUCore.DYNAMIC, cpuArch = CPUArch.PENTIUM, cpuCycles = "max", ramMB = 16
            ) to AutoConfigMatch.EngineFamily("Doom / id Tech 1", false)
        }
        if (upperBases.any { it.endsWith(".GRP") }) {
            return profile.copy(
                soundCard = SoundCard.SB16, midiSynth = MidiSynth.FLUIDSYNTH,
                cpuCore = CPUCore.DYNAMIC, cpuArch = CPUArch.PENTIUM, cpuCycles = "max", ramMB = 32
            ) to AutoConfigMatch.EngineFamily("Build Engine", false)
        }
        if ("DOS4GW.EXE" in upperBases || "DOS32A.EXE" in upperBases) {
            return profile.copy(
                soundCard = SoundCard.SB16, midiSynth = MidiSynth.FLUIDSYNTH,
                cpuCore = CPUCore.DYNAMIC, cpuArch = CPUArch.PENTIUM, cpuCycles = "max", ramMB = 32
            ) to AutoConfigMatch.EngineFamily("DOS/4GW 32-bit", false)
        }

        return profile to AutoConfigMatch.GenericBalanced
    }

    private fun findActualExe(folder: File, preferred: List<String>): String? {
        val list = folder.listFiles() ?: return null
        val byUpper = list.associateBy { it.name.uppercase() }
        for (p in preferred) {
            val actual = byUpper[p.uppercase()]
            if (actual != null) return actual.name
        }
        return null
    }

    companion object {
        fun loadFromAssets(context: Context): GameDatabase {
            val raw = context.assets.open("game_profiles.json").bufferedReader().use { it.readText() }
            return parseJson(raw)
        }

        fun parseJson(raw: String): GameDatabase {
            val arr = JSONArray(raw)
            val list = mutableListOf<GameDatabaseEntry>()
            for (i in 0 until arr.length()) {
                val o = arr.getJSONObject(i)
                val exes = mutableListOf<String>()
                val exArr = o.optJSONArray("executables")
                if (exArr != null) for (j in 0 until exArr.length()) exes.add(exArr.getString(j))
                val markers = mutableListOf<String>()
                val mkArr = o.optJSONArray("markerFiles")
                if (mkArr != null) for (j in 0 until mkArr.length()) markers.add(mkArr.getString(j))
                val aliases = mutableListOf<String>()
                val alArr = o.optJSONArray("aliases")
                if (alArr != null) for (j in 0 until alArr.length()) aliases.add(alArr.getString(j))

                val shaderStr = o.optString("shader", "crtAuto")
                val shader = when (shaderStr) {
                    "sharp" -> ShaderMode.SHARP
                    "none" -> ShaderMode.NONE
                    else -> ShaderMode.CRT_AUTO
                }
                list.add(
                    GameDatabaseEntry(
                        id = o.getString("id"),
                        title = o.getString("title"),
                        studio = o.optString("studio", ""),
                        year = o.optInt("year", 1994),
                        genre = o.optString("genre", "DOS"),
                        color = PastelColor.fromKey(o.optString("color", "cyan")),
                        executables = exes,
                        markerFiles = markers,
                        aliases = aliases,
                        shader = shader,
                        soundCard = SoundCard.fromKey(o.optString("soundCard", "sb16")),
                        midiSynth = MidiSynth.fromKey(o.optString("midiSynth", "fluidsynth")),
                        cpuCore = CPUCore.fromKey(o.optString("cpuCore", "auto")),
                        cpuArch = CPUArch.fromKey(o.optString("cpuArch", "pentium")),
                        cpuCycles = o.optString("cpuCycles", "auto"),
                        ramMB = o.optInt("ramMB", 16),
                        xms = o.optBoolean("xms", true),
                        ems = o.optBoolean("ems", true),
                        recommendedArgs = o.optString("recommendedArgs", "")
                    )
                )
            }
            return GameDatabase(list)
        }

        fun normalize(text: String): String {
            val decomposed = Normalizer.normalize(text, Normalizer.Form.NFD)
            val stripped = decomposed.replace(Regex("\\p{InCombiningDiacriticalMarks}+"), "")
            return stripped.lowercase().split(Regex("[^a-z0-9]+")).filter { it.isNotBlank() }.joinToString(" ")
        }

        private fun collectRelativeFiles(root: File, maxDepth: Int): List<String> {
            val out = mutableListOf<String>()
            fun walk(dir: File, prefix: String, depth: Int) {
                if (depth > maxDepth) return
                val entries = dir.listFiles() ?: return
                for (item in entries) {
                    if (item.name.startsWith(".")) continue
                    val rel = if (prefix.isEmpty()) item.name else "$prefix/${item.name}"
                    if (item.isDirectory) {
                        if (depth < maxDepth) walk(item, rel, depth + 1)
                    } else {
                        out.add(rel)
                    }
                }
            }
            walk(root, "", 0)
            return out
        }
    }
}
