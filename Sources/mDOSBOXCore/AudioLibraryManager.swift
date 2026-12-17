import Foundation

public struct SoundfontPack: Identifiable, Equatable, Sendable {
    public let id: String
    public let fileName: String
    public let title: String
    public let sizeMB: Double
    public let descKey: String
    public let downloadURL: URL
    public let bundled: Bool

    public init(
        id: String,
        fileName: String,
        title: String,
        sizeMB: Double,
        descKey: String,
        downloadURL: URL,
        bundled: Bool = false
    ) {
        self.id = id
        self.fileName = fileName
        self.title = title
        self.sizeMB = sizeMB
        self.descKey = descKey
        self.downloadURL = downloadURL
        self.bundled = bundled
    }

    /// Size with the language's decimal separator and unit (MB, Mo).
    public var sizeLabel: String {
        let number = sizeMB.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "%.0f", sizeMB)
            : String(format: "%.1f", locale: Locale(identifier: Localization.shared.currentLanguage), sizeMB)
        return "\(number) \(L("unit.mb"))"
    }
}

public enum AudioLibraryManager {
    public static let bundledSF2Name = "TimGM6mb.sf2"

    public static let catalog: [SoundfontPack] = [
        SoundfontPack(
            id: "timgm6mb",
            fileName: bundledSF2Name,
            title: "TimGM6mb (GM)",
            sizeMB: 5.7,
            descKey: "settings.audio.pack.timgm",
            downloadURL: URL(string: "https://raw.githubusercontent.com/craffel/pretty-midi/main/pretty_midi/TimGM6mb.sf2")!,
            bundled: true
        ),
        SoundfontPack(
            id: "generaluser_gs",
            fileName: "GeneralUser-GS.sf2",
            title: "GeneralUser GS (SC-55)",
            sizeMB: 31,
            descKey: "settings.audio.pack.generaluser",
            downloadURL: URL(string: "https://raw.githubusercontent.com/mrbumpy409/GeneralUser-GS/main/GeneralUser-GS.sf2")!
        ),
        SoundfontPack(
            id: "fluidr3_gm",
            fileName: "FluidR3_GM.sf2",
            title: "FluidR3 GM (Symphonique)",
            sizeMB: 141,
            descKey: "settings.audio.pack.fluidr3",
            downloadURL: URL(string: "https://raw.githubusercontent.com/urish/cinto/master/media/FluidR3%20GM.sf2")!
        )
    ]

    /// Copie le SoundFont libre embarqué dans le bundle vers `AppPaths.soundfontsDir` s'il est absent.
    public static func ensureBundledSoundfont() {
        try? AppPaths.ensureDirectories()
        let fm = FileManager.default
        let dest = AppPaths.soundfontsDir.appendingPathComponent(bundledSF2Name)
        if fm.fileExists(atPath: dest.path) && isValidSoundfont(at: dest) {
            return
        }
        guard let src = findBundledSoundfont() else { return }
        let tmp = AppPaths.soundfontsDir.appendingPathComponent("\(bundledSF2Name).part")
        try? fm.removeItem(at: tmp)
        do {
            try fm.copyItem(at: src, to: tmp)
            if isValidSoundfont(at: tmp) {
                if fm.fileExists(atPath: dest.path) { try? fm.removeItem(at: dest) }
                try fm.moveItem(at: tmp, to: dest)
            } else {
                try? fm.removeItem(at: tmp)
            }
        } catch {
            try? fm.removeItem(at: tmp)
        }
    }

    private static func findBundledSoundfont() -> URL? {
        if let u = Bundle.main.url(forResource: "TimGM6mb", withExtension: "sf2", subdirectory: "SoundFonts") {
            return u
        }
        if let res = Bundle.main.resourceURL {
            let candidate = res.appendingPathComponent("SoundFonts/\(bundledSF2Name)")
            if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
        }
        return nil
    }

    public static func isValidSoundfont(at url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 12), data.count == 12 else { return false }
        return data[0] == 0x52 && data[1] == 0x49 && data[2] == 0x46 && data[3] == 0x46 &&
            data[8] == 0x73 && data[9] == 0x66 && data[10] == 0x62 && data[11] == 0x6B
    }

    /// Détecte la présence d'un dossier `ULTRASND` (Gravis Ultrasound) à la racine du dossier du jeu.
    public static func hasUltrasndDirectory(in gameFolder: URL) -> Bool {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: gameFolder,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return false }
        return entries.contains { url in
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            return isDir && url.lastPathComponent.lowercased() == "ultrasnd"
        }
    }

    /// Pour les jeux Sierra SCI (Gabriel Knight, Police Quest IV, Space Quest 6, etc.) :
    /// si `RESOURCE.CFG` est incomplet (`soundDrv`/`audioDrv`/`videoDrv` absent ou chemin `\SIERRA\...` cassé),
    /// génère une copie réparée isolée dans `profilesDir` sans modifier les fichiers originaux du jeu.
    /// Retourne le dossier contenant `RESOURCE.CFG` à monter sur `E:` (lancé via `SIERRA.EXE E:\RESOURCE.CFG`).
    public static func prepareSierraResourceCfgIfNeeded(
        gameFolder: URL,
        executable: String,
        midiAvailable: Bool,
        profilesDir: URL,
        gameID: UUID
    ) -> URL? {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: gameFolder.path, isDirectory: &isDir), isDir.boolValue else { return nil }

        let exeBase = URL(fileURLWithPath: executable.replacingOccurrences(of: "\\", with: "/")).lastPathComponent.uppercased()
        guard exeBase == "SIERRA.EXE" || exeBase == "SCIV.EXE" || exeBase == "SCIDHUV.EXE" else { return nil }

        guard let entries = try? fm.contentsOfDirectory(at: gameFolder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return nil
        }
        var byUpper: [String: URL] = [:]
        for e in entries { byUpper[e.lastPathComponent.uppercased()] = e }

        guard let resFile = byUpper["RESOURCE.CFG"],
              let raw = (try? String(contentsOf: resFile, encoding: .utf8)) ?? (try? String(contentsOf: resFile, encoding: .isoLatin1)) else {
            return nil
        }

        var parsed: [String: String] = [:]
        var keyOrder: [String] = []
        for line in raw.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed.hasPrefix("#") || trimmed.hasPrefix(";") { continue }
            guard let eq = trimmed.firstIndex(of: "=") else { continue }
            let key = trimmed[..<eq].trimmingCharacters(in: .whitespaces)
            let value = trimmed[trimmed.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            if key.isEmpty { continue }
            let lower = key.lowercased()
            if parsed[lower] == nil { keyOrder.append(key) }
            parsed[lower] = value
        }

        let hasSound = !(parsed["sounddrv"] ?? "").isEmpty
        let hasAudio = !(parsed["audiodrv"] ?? "").isEmpty
        let hasVideo = !(parsed["videodrv"] ?? "").isEmpty
        let dirVal = parsed["directory"] ?? ""
        let brokenDir = dirVal.hasPrefix("\\") || dirVal.contains(":")
        if hasSound && hasAudio && hasVideo && !brokenDir {
            return nil
        }

        func pickDriver(_ candidates: [String]) -> String? {
            for c in candidates {
                if let found = byUpper[c.uppercased()] { return found.lastPathComponent }
            }
            return nil
        }

        let videoDrv = pickDriver(["VESA.DRV", "VGA.DRV", "VGA320.DRV"])
        let soundDrv = midiAvailable
            ? pickDriver(["GENMIDI.DRV", "SBPRO.DRV", "ADL.DRV", "SADL.DRV"])
            : pickDriver(["ADL.DRV", "SBPRO.DRV", "GENMIDI.DRV", "SADL.DRV"])
        let audioDrv = pickDriver(["DACBLAST.DRV", "DACPRO16.DRV", "DACPRO.DRV"])

        var outLines: [String] = []
        var written: Set<String> = []
        for origKey in keyOrder {
            let low = origKey.lowercased()
            var value = parsed[low] ?? ""
            if low == "directory" && brokenDir {
                value = "."
            } else if low == "videodrv" && value.isEmpty, let v = videoDrv {
                value = v
            } else if low == "sounddrv" && value.isEmpty, let s = soundDrv {
                value = s
            } else if low == "audiodrv" && value.isEmpty, let a = audioDrv {
                value = a
            }
            outLines.append("\(origKey) = \(value)")
            written.insert(low)
        }

        if !written.contains("videodrv"), let v = videoDrv { outLines.append("videoDrv = \(v)") }
        if !written.contains("sounddrv"), let s = soundDrv { outLines.append("soundDrv = \(s)") }
        if !written.contains("audiodrv"), let a = audioDrv { outLines.append("audioDrv = \(a)") }
        if !written.contains("joydrv") { outLines.append("joyDrv = NO") }
        if !written.contains("audiosize") { outLines.append("audioSize = 32k") }
        if !written.contains("patchdir") { outLines.append("patchDir = .\\") }

        let safeID = String(gameID.uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(8))
        let cfgDir = profilesDir.appendingPathComponent("sierra_\(safeID)", isDirectory: true)
        try? fm.createDirectory(at: cfgDir, withIntermediateDirectories: true)
        let outFile = cfgDir.appendingPathComponent("RESOURCE.CFG")
        try? (outLines.joined(separator: "\r\n") + "\r\n").write(to: outFile, atomically: true, encoding: .utf8)
        return cfgDir
    }
}
