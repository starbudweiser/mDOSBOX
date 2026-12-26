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
        var cdImg = entries.first { url in
            let dir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            return !dir && cdExts.contains(url.pathExtension.lowercased())
        }
        var cdName = cdImg?.lastPathComponent
        // Image brute .BIN sans .CUE : on écrit le .CUE à part, sans toucher au jeu
        if cdImg == nil,
           let bin = entries.first(where: { $0.pathExtension.lowercased() == "bin" && rawSectorMode($0) != nil }),
           let mode = rawSectorMode(bin) {
            cdName = bin.lastPathComponent
            if !dryRun {
                let cue = profilesDir.appendingPathComponent("\(gameID).cue")
                let text = rawCue(bin, mode: mode)
                if (try? text.write(to: cue, atomically: true, encoding: .utf8)) != nil { cdImg = cue }
            }
        }
        if let name = cdName {
            fixes.append("CD D:\\ (\(name))")
        }

        // id Tech 1 (Doom / Heretic / Hexen)
        let hasWad = entries.contains { $0.pathExtension.lowercased() == "wad" }
        if hasWad && (byUpper["DEFAULT.CFG"] != nil || byUpper["HEXEN.CFG"] != nil) {
            fixes.append("id Tech 1 Audio")
        }

        return DOSDoctorReport(fixes: fixes, enableGus: enableGus, sierraCfgDir: sierraCfgDir, cdImageURL: cdImg)
    }

    /// .CUE d'une image brute : la piste de données, puis, s'il reste des secteurs sans
    /// synchronisation, une piste audio (musique et voix CD).
    static func rawCue(_ bin: URL, mode: Int) -> String {
        var cue = "FILE \"\(bin.path)\" BINARY\n  TRACK 01 MODE\(mode)/2352\n    INDEX 01 00:00:00\n"
        guard let h = try? FileHandle(forReadingFrom: bin), let size = try? h.seekToEnd() else { return cue }
        defer { try? h.close() }
        let total = Int(size / 2352)
        var lo = 0, hi = total - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            guard (try? h.seek(toOffset: UInt64(mid) * 2352)) != nil,
                  let d = try? h.read(upToCount: 12), d.count == 12 else { return cue }
            let b = [UInt8](d)
            if b[0] == 0 && b[11] == 0 && b[1...10].allSatisfy({ $0 == 0xFF }) { lo = mid } else { hi = mid - 1 }
        }
        let end = lo + 1
        if end < total {
            cue += String(format: "  TRACK 02 AUDIO\n    INDEX 01 %02d:%02d:%02d\n", end / 4500, end / 75 % 60, end % 75)
        }
        return cue
    }

    /// Mode (1 ou 2) d'une image CD à secteurs bruts, reconnue à son motif de synchronisation.
    private static func rawSectorMode(_ url: URL) -> Int? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let d = try? handle.read(upToCount: 16), d.count == 16 else { return nil }
        let h = [UInt8](d)
        guard h[0] == 0, h[11] == 0, h[1...10].allSatisfy({ $0 == 0xFF }), h[15] == 1 || h[15] == 2 else { return nil }
        return Int(h[15])
    }
}
