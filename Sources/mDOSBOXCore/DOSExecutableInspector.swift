import Foundation

public enum ExecutableFormat: String, Equatable, Sendable {
    case dosCom
    case dosBat
    case dosExe          // MZ 16-bit ou DOS extender (DOS/4GW, LE, LX, BW)
    case windowsPE       // Windows 32/64-bit (PE\0\0) — incompatible DOSBox
    case windowsNE       // Windows 3.x 16-bit (NE) — nécessite Windows 3.1 dans DOSBox
    case unknown

    public var isDOSCompatible: Bool {
        switch self {
        case .dosCom, .dosBat, .dosExe:
            return true
        case .windowsPE, .windowsNE, .unknown:
            return false
        }
    }
}

public struct ScannedExecutable: Equatable, Hashable, Sendable {
    public let relativePath: String
    public let format: ExecutableFormat

    public init(relativePath: String, format: ExecutableFormat) {
        self.relativePath = relativePath
        self.format = format
    }
}

public struct GOGImportHint: Equatable, Sendable {
    public let executable: String?
    public let arguments: String
    public let cdImageRelativePath: String?

    public init(executable: String?, arguments: String = "", cdImageRelativePath: String? = nil) {
        self.executable = executable
        self.arguments = arguments
        self.cdImageRelativePath = cdImageRelativePath
    }
}

public enum DOSExecutableInspector {
    /// Inspecte l'en-tête binaire réel d'un fichier pour distinguer MS-DOS (.COM/.BAT/.EXE MZ) d'un binaire Windows (PE/NE).
    public static func inspect(fileURL: URL) -> ExecutableFormat {
        let ext = fileURL.pathExtension.lowercased()
        if ext == "com" { return .dosCom }
        if ext == "bat" { return .dosBat }
        guard ext == "exe" else { return .unknown }

        guard let handle = try? FileHandle(forReadingFrom: fileURL) else { return .unknown }
        defer { try? handle.close() }

        guard let header = try? handle.read(upToCount: 64), header.count >= 2 else { return .unknown }
        let b0 = header[0]
        let b1 = header[1]
        // Signature MZ (0x4D 0x5A) ou ZM (0x5A 0x4D)
        guard (b0 == 0x4D && b1 == 0x5A) || (b0 == 0x5A && b1 == 0x4D) else {
            return .unknown
        }

        // Vérifier le pointeur e_lfanew (offset 0x3C) uniquement si l'en-tête a 64 octets
        if header.count >= 64 {
            let relocOffset = UInt16(header[0x18]) | (UInt16(header[0x19]) << 8)
            if relocOffset >= 0x40 {
                let peOffset = UInt32(header[0x3C])
                    | (UInt32(header[0x3D]) << 8)
                    | (UInt32(header[0x3E]) << 16)
                    | (UInt32(header[0x3F]) << 24)
                if peOffset >= 64 && peOffset < 16 * 1024 * 1024 {
                    do {
                        try handle.seek(toOffset: UInt64(peOffset))
                        if let sig = try handle.read(upToCount: 4), sig.count >= 2 {
                            // Windows PE32 / PE32+ : "PE\0\0"
                            if sig.count == 4 && sig[0] == 0x50 && sig[1] == 0x45 && sig[2] == 0x00 && sig[3] == 0x00 {
                                return .windowsPE
                            }
                            // Windows 16-bit NE : "NE"
                            if sig[0] == 0x4E && sig[1] == 0x45 {
                                return .windowsNE
                            }
                            // DOS/4GW ou DOS extender (LE / LX / BW) : 100 % MS-DOS compatible
                            if (sig[0] == 0x4C && (sig[1] == 0x45 || sig[1] == 0x58)) || (sig[0] == 0x42 && sig[1] == 0x57) {
                                return .dosExe
                            }
                        }
                    } catch {
                        // offset hors fichier -> pur MZ DOS
                    }
                }
            }
        }
        return .dosExe
    }

    /// Parse un éventuel fichier GOG `dosbox_*_single.conf` dans le dossier pour extraire CD-ROM et commande de lancement.
    public static func parseGOGConf(in folderURL: URL) -> GOGImportHint? {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return nil
        }
        let confs = items.filter {
            let n = $0.lastPathComponent.lowercased()
            return n.hasPrefix("dosbox") && n.hasSuffix(".conf")
        }.sorted { a, b in
            let aSingle = a.lastPathComponent.lowercased().contains("single")
            let bSingle = b.lastPathComponent.lowercased().contains("single")
            if aSingle != bSingle { return aSingle }
            return a.lastPathComponent < b.lastPathComponent
        }

        for confURL in confs {
            guard let text = try? String(contentsOf: confURL, encoding: .utf8) else { continue }
            var inAutoexec = false
            var cdPath: String?
            var foundExe: String?
            var foundArgs = ""

            for raw in text.components(separatedBy: .newlines) {
                let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if line.isEmpty || line.hasPrefix("#") || line.lowercased().hasPrefix("@echo") || line.lowercased().hasPrefix("rem ") {
                    continue
                }
                if line.hasPrefix("[") && line.hasSuffix("]") {
                    inAutoexec = line.lowercased() == "[autoexec]"
                    continue
                }
                guard inAutoexec else { continue }
                let low = line.lowercased()
                if low.hasPrefix("imgmount ") {
                    if let q1 = line.firstIndex(of: "\""),
                       let q2 = line[line.index(after: q1)...].firstIndex(of: "\"") {
                        cdPath = String(line[line.index(after: q1)..<q2]).replacingOccurrences(of: "\\", with: "/")
                    }
                    continue
                }
                if low.hasPrefix("mount ") || low == "c:" || low == "d:" || low == "exit" || low == "cls" || low.hasPrefix("cd ") || low.hasPrefix("set ") {
                    continue
                }
                let cleaned = low.hasPrefix("call ") ? String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces) : line
                let parts = cleaned.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
                if let first = parts.first {
                    let token = String(first)
                    let ext = URL(fileURLWithPath: token).pathExtension.lowercased()
                    if ["exe", "com", "bat"].contains(ext) {
                        foundExe = token.replacingOccurrences(of: "\\", with: "/")
                        if parts.count > 1 { foundArgs = String(parts[1]) }
                        break
                    }
                }
            }

            if foundExe != nil || cdPath != nil {
                return GOGImportHint(executable: foundExe, arguments: foundArgs, cdImageRelativePath: cdPath)
            }
        }
        return nil
    }
}
