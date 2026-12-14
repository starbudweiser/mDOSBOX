import Foundation

public struct DOSDoctorReport: Equatable, Sendable {
    public let fixes: [String]
    public let enableGus: Bool
    public let sierraCfgDir: URL?
    public let cdImageURL: URL?

    public var hasFixes: Bool { !fixes.isEmpty }
    public var summary: String { fixes.joined(separator: " · ") }
}

/// Docteur DOS non-destructif : détecte et répare à la volée dans un dossier isolé
/// les configs Sierra SCI, Gravis Ultrasound (ULTRASND), Build Engine, id Tech 1 et CD-ROM.
public enum DOSDoctor {
    public static func diagnoseAndPrepare(
        gameFolder: URL,
        executable: String,
        midiAvailable: Bool,
        profilesDir: URL,
        gameID: UUID,
        dryRun: Bool = false
    ) -> DOSDoctorReport {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: gameFolder.path, isDirectory: &isDir), isDir.boolValue,
              let entries = try? fm.contentsOfDirectory(
                at: gameFolder,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
              ) else {
            return DOSDoctorReport(fixes: [], enableGus: false, sierraCfgDir: nil, cdImageURL: nil)
        }

        var byUpper: [String: URL] = [:]
        for e in entries { byUpper[e.lastPathComponent.uppercased()] = e }

        var fixes: [String] = []
        var enableGus = AudioLibraryManager.hasUltrasndDirectory(in: gameFolder)
        if enableGus {
            fixes.append("GUS IRQ 5 (ULTRASND)")
        }

        // Build Engine (Blood, Duke 3D, Redneck Rampage, Shadow Warrior)
        for cfgName in ["BLOOD.CFG", "REDNECK.CFG", "DUKE3D.CFG", "SW.CFG"] {
            guard let url = byUpper[cfgName],
                  let txt = (try? String(contentsOf: url, encoding: .utf8)) ?? (try? String(contentsOf: url, encoding: .isoLatin1)) else {
                continue
            }
            if txt.range(of: "FXDevice = 9", options: .caseInsensitive) != nil ||
                txt.range(of: "MusicDevice = 9", options: .caseInsensitive) != nil {
                enableGus = true
                if !fixes.contains("GUS IRQ 5 (ULTRASND)") {
                    fixes.append("Build Engine GUS")
                }
            }
        }

        // Sierra SCI (RESOURCE.CFG)
        var sierraCfgDir: URL? = nil
        if let resFile = byUpper["RESOURCE.CFG"],
           let txt = (try? String(contentsOf: resFile, encoding: .utf8)) ?? (try? String(contentsOf: resFile, encoding: .isoLatin1)) {
            let lower = txt.lowercased()
            let needsRepair = !lower.contains("sounddrv") ||
                !lower.contains("audiodrv") ||
                !lower.contains("videodrv") ||
                lower.contains("directory = \\") ||
                lower.contains("directory=\\")
            if needsRepair {
                fixes.append(midiAvailable ? "Sierra SCI (GENMIDI + DAC)" : "Sierra SCI (AdLib + DAC)")
                if !dryRun {
                    sierraCfgDir = AudioLibraryManager.prepareSierraResourceCfgIfNeeded(
                        gameFolder: gameFolder,
                        executable: executable,
                        midiAvailable: midiAvailable,
                        profilesDir: profilesDir,
                        gameID: gameID
                    )
                }
            }
        }

        // Image CD-ROM auto
        let cdExts: Set<String> = ["cue", "iso", "gog"]
        let cdImg = entries.first { url in
            let dir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            return !dir && cdExts.contains(url.pathExtension.lowercased())
        }
        if let cd = cdImg {
            fixes.append("CD D:\\ (\(cd.lastPathComponent))")
        }

        // id Tech 1 (Doom / Heretic / Hexen)
        let hasWad = entries.contains { $0.pathExtension.lowercased() == "wad" }
        if hasWad && (byUpper["DEFAULT.CFG"] != nil || byUpper["HEXEN.CFG"] != nil) {
            fixes.append("id Tech 1 Audio")
        }

        return DOSDoctorReport(fixes: fixes, enableGus: enableGus, sierraCfgDir: sierraCfgDir, cdImageURL: cdImg)
    }
}
