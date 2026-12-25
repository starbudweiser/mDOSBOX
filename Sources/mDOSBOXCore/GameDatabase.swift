import Foundation

public struct GameDatabaseEntry: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let studio: String
    public let year: Int
    public let genre: String
    public let color: PastelColor
    public let executables: [String]
    public let markerFiles: [String]
    public let aliases: [String]
    public let shader: GLShader
    public let aspect: AspectMode
    public let soundCard: SoundCard
    public let midiSynth: MidiSynth
    public let audioFx: AudioFX
    public let cpuCore: CPUCore
    public let cpuArch: CPUArch
    public let cpuCycles: String
    public let ramMB: Int
    public let xms: Bool
    public let ems: Bool
    public let recommendedArgs: String
}

public enum AutoConfigMatch: Equatable, Sendable {
    case exact(GameDatabaseEntry, usedMt32Fallback: Bool)
    case engineFamily(name: String, preset: HardwarePreset, usedMt32Fallback: Bool)
    case genericBalanced
}

public final class GameDatabase {
    public static let shared = GameDatabase()

    public let entries: [GameDatabaseEntry]

    public init(entries: [GameDatabaseEntry]? = nil) {
        if let entries {
            self.entries = entries
        } else {
            self.entries = Self.loadBundledEntries()
        }
    }

    private static func loadBundledEntries() -> [GameDatabaseEntry] {
        let candidates: [URL?] = [
            Bundle.main.url(forResource: "game_profiles", withExtension: "json", subdirectory: "Database"),
            Bundle.module.url(forResource: "game_profiles", withExtension: "json", subdirectory: "Database"),
            Bundle.module.url(forResource: "game_profiles", withExtension: "json")
        ]
        for case let url? in candidates {
            if let data = try? Data(contentsOf: url),
               let decoded = try? JSONDecoder().decode([GameDatabaseEntry].self, from: data) {
                return decoded
            }
        }
        return []
    }

    /// Identifie un jeu à partir des fichiers présents dans son dossier, de son exécutable et de son nom.
    public func identify(folderPath: String, executable: String = "", titleHint: String = "") -> AutoConfigMatch {
        let expanded = AppPaths.expandTilde(folderPath)
        let folderURL = URL(fileURLWithPath: expanded, isDirectory: true)
        let folderName = Self.normalize(folderURL.lastPathComponent)
        let normalizedTitle = Self.normalize(titleHint)
        let trimmedExe = executable.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedExe = URL(fileURLWithPath: trimmedExe).lastPathComponent.uppercased()

        // Ne jamais identifier un binaire Windows PE (ex. Special Edition 2010) comme un jeu MS-DOS
        if !trimmedExe.isEmpty {
            let exeURL = folderURL.appendingPathComponent(trimmedExe)
            if FileManager.default.fileExists(atPath: exeURL.path) {
                let fmt = DOSExecutableInspector.inspect(fileURL: exeURL)
                if fmt == .windowsPE {
                    return .genericBalanced
                }
            }
        }

        let scannedFiles = Self.collectRelativeFiles(in: folderURL, maxDepth: 2)
        let upperFileNames = Set(scannedFiles.map { $0.uppercased() })
        let upperBaseNames = Set(scannedFiles.map { URL(fileURLWithPath: $0).lastPathComponent.uppercased() })

        var bestEntry: GameDatabaseEntry?
        var bestScore = 0

        for entry in entries {
            var score = 0

            // 1. Fichiers marqueurs exacts (signal le plus fiable : WAD, GRP, 000, PAK...)
            for marker in entry.markerFiles {
                let m = marker.uppercased()
                if upperFileNames.contains(m) || upperBaseNames.contains(m) {
                    score += 55
                }
            }

            // 2. Exécutable exact dans le dossier ou sélectionné
            for exe in entry.executables {
                let e = exe.uppercased()
                if !normalizedExe.isEmpty && normalizedExe == e {
                    score += 45
                } else if upperBaseNames.contains(e) {
                    score += 35
                }
            }

            // 3. Nom du dossier ou titre saisi correspondant aux alias ou au titre canonique
            let entryNormTitle = Self.normalize(entry.title)
            if !normalizedTitle.isEmpty && (normalizedTitle == entryNormTitle || entry.aliases.contains(where: { Self.normalize($0) == normalizedTitle })) {
                score += 40
            } else if !folderName.isEmpty && (folderName == entryNormTitle || entry.aliases.contains(where: { Self.normalize($0) == folderName })) {
                score += 35
            } else {
                for alias in entry.aliases {
                    let normAlias = Self.normalize(alias)
                    guard normAlias.count >= 4 else { continue }
                    if normalizedTitle.contains(normAlias) || folderName.contains(normAlias) {
                        score += 18
                        break
                    }
                }
            }

            if score > bestScore {
                bestScore = score
                bestEntry = entry
            }
        }

        if let entry = bestEntry, bestScore >= 35 {
            return .exact(entry, usedMt32Fallback: false)
        }

        // Détection de famille de moteur DOS si le titre exact n'est pas dans la base
        if upperBaseNames.contains(where: { $0.hasSuffix(".WAD") }) {
            return .engineFamily(name: "Doom / id Tech 1", preset: .pentiumSc55, usedMt32Fallback: false)
        }
        if upperBaseNames.contains(where: { $0.hasSuffix(".GRP") }) {
            return .engineFamily(name: "Build Engine", preset: .pentiumSc55, usedMt32Fallback: false)
        }
        if upperBaseNames.contains("MONSTER.SOU") || upperBaseNames.contains(where: { $0.hasSuffix(".000") && $0 != "RESOURCE.000" }) {
            return .engineFamily(name: "LucasArts SCUMM", preset: .vgaMt32, usedMt32Fallback: false)
        }
        if upperBaseNames.contains("RESOURCE.000") || upperBaseNames.contains("SIERRA.EXE") {
            return .engineFamily(name: "Sierra SCI", preset: .vgaMt32, usedMt32Fallback: false)
        }
        if upperBaseNames.contains("DOS4GW.EXE") || upperBaseNames.contains("DOS32A.EXE") {
            return .engineFamily(name: "DOS/4GW 32-bit", preset: .pentiumSc55, usedMt32Fallback: false)
        }

        return .genericBalanced
    }

    /// Applique la configuration optimale détectée au profil de jeu (avec repli MT-32 → FluidSynth si ROM absente).
    @discardableResult
    public func applyAutoConfig(to game: inout GameProfile, hasMt32Roms: Bool) -> AutoConfigMatch {
        let rawMatch = identify(folderPath: game.folderPath, executable: game.executable, titleHint: game.title)
        switch rawMatch {
        case .exact(let entry, _):
            game.title = entry.title
            if !entry.studio.isEmpty { game.studio = entry.studio }
            game.year = entry.year
            game.genre = entry.genre
            game.color = entry.color
            game.shader = entry.shader
            game.aspect = entry.aspect
            game.soundCard = entry.soundCard
            var mt32Fallback = false
            if entry.midiSynth == .mt32 && !hasMt32Roms {
                game.midiSynth = .fluidsynth
                mt32Fallback = true
            } else {
                game.midiSynth = entry.midiSynth
            }
            game.audioFx = entry.audioFx
            game.cpuCore = entry.cpuCore
            game.cpuArch = entry.cpuArch
            game.cpuCycles = entry.cpuCycles
            game.ramMB = entry.ramMB
            game.xms = entry.xms
            game.ems = entry.ems
            if game.arguments.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !entry.recommendedArgs.isEmpty {
                game.arguments = entry.recommendedArgs
            }
            if let matchedExe = findMatchingExecutable(in: game.folderPath, preferred: entry.executables) {
                game.executable = matchedExe
            }
            game.matchedDatabaseID = entry.id
            game.customConfOverride = false
            return .exact(entry, usedMt32Fallback: mt32Fallback)

        case .engineFamily(let name, let preset, _):
            preset.apply(to: &game)
            var mt32Fallback = false
            if game.midiSynth == .mt32 && !hasMt32Roms {
                game.midiSynth = .fluidsynth
                mt32Fallback = true
            }
            game.customConfOverride = false
            return .engineFamily(name: name, preset: preset, usedMt32Fallback: mt32Fallback)

        case .genericBalanced:
            // Jeu inconnu : le shader choisi (réglage par défaut ou fiche) est conservé.
            let shader = game.shader
            HardwarePreset.auto.apply(to: &game)
            game.shader = shader
            game.customConfOverride = false
            return .genericBalanced
        }
    }

    private func findMatchingExecutable(in folderPath: String, preferred: [String]) -> String? {
        let folderURL = URL(fileURLWithPath: AppPaths.expandTilde(folderPath), isDirectory: true)
        guard let items = try? FileManager.default.contentsOfDirectory(atPath: folderURL.path) else {
            return preferred.first
        }
        let map = Dictionary(items.map { ($0.uppercased(), $0) }, uniquingKeysWith: { first, _ in first })
        for candidate in preferred {
            if let actual = map[candidate.uppercased()] {
                return actual
            }
        }
        return nil
    }

    private static func collectRelativeFiles(in root: URL, maxDepth: Int) -> [String] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: root.path) else { return [] }
        var result: [String] = []
        func walk(_ dir: URL, prefix: String, depth: Int) {
            guard depth <= maxDepth,
                  let entries = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else { return }
            for item in entries {
                let rel = prefix.isEmpty ? item.lastPathComponent : "\(prefix)/\(item.lastPathComponent)"
                let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                if isDir {
                    if depth < maxDepth { walk(item, prefix: rel, depth: depth + 1) }
                } else {
                    result.append(rel)
                }
            }
        }
        walk(root, prefix: "", depth: 0)
        return result
    }

    public static func normalize(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
