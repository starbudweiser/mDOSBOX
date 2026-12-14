import Foundation

public enum MediaAndSavesManager {
    private static let imageExts: Set<String> = ["png", "jpg", "jpeg", "bmp", "webp"]
    private static let videoExts: Set<String> = ["mp4", "avi", "mkv", "mov"]
    private static let audioExts: Set<String> = ["wav", "flac", "ogg", "mp3"]

    public static func listAudioRecordings(for gameID: UUID) -> [SaveSnapshot] {
        let dir = AppPaths.capturesDir(for: gameID)
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        return urls
            .filter { audioExts.contains($0.pathExtension.lowercased()) }
            .map { u in
                let vals = try? u.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
                return SaveSnapshot(
                    url: u,
                    date: vals?.contentModificationDate ?? Date.distantPast,
                    sizeBytes: Int64(vals?.fileSize ?? 0)
                )
            }
            .sorted { $0.date > $1.date }
    }

    /// Time Machine automatique : sauvegarde silencieuse avec rotation (max 10 instantanés auto).
    public static func createAutoSnapshot(for game: GameProfile) {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let label = "auto_\(df.string(from: Date()))"
        _ = try? createSnapshot(for: game, label: label)
        let autos = listSnapshots(for: game.id).filter { $0.url.lastPathComponent.hasPrefix("auto_") }
        if autos.count > 10 {
            for old in autos.dropFirst(10) {
                try? deleteSnapshot(old)
            }
        }
    }

    public static func listMedia(for gameID: UUID) -> [MediaItem] {
        let dir = AppPaths.capturesDir(for: gameID)
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var items: [MediaItem] = []
        for u in urls {
            let ext = u.pathExtension.lowercased()
            let kind: MediaItem.Kind
            if imageExts.contains(ext) {
                kind = .image
            } else if videoExts.contains(ext) {
                kind = .video
            } else {
                continue
            }
            let vals = try? u.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            items.append(MediaItem(
                url: u,
                kind: kind,
                date: vals?.contentModificationDate ?? Date.distantPast,
                sizeBytes: Int64(vals?.fileSize ?? 0)
            ))
        }
        return items.sorted { $0.date > $1.date }
    }

    public static func mediaCounts(for gameID: UUID) -> (images: Int, videos: Int) {
        let items = listMedia(for: gameID)
        let imgs = items.filter { $0.kind == .image }.count
        let vids = items.filter { $0.kind == .video }.count
        return (imgs, vids)
    }

    public static func listSnapshots(for gameID: UUID) -> [SaveSnapshot] {
        let dir = AppPaths.backupsDir(for: gameID)
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        return urls
            .filter { $0.pathExtension.lowercased() == "zip" }
            .map { u in
                let vals = try? u.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
                return SaveSnapshot(
                    url: u,
                    date: vals?.contentModificationDate ?? Date.distantPast,
                    sizeBytes: Int64(vals?.fileSize ?? 0)
                )
            }
            .sorted { $0.date > $1.date }
    }

    @discardableResult
    public static func createSnapshot(for game: GameProfile, label: String? = nil) throws -> SaveSnapshot {
        let fm = FileManager.default
        let sourcePath = AppPaths.expandTilde(game.folderPath)
        guard fm.fileExists(atPath: sourcePath) else {
            throw LibraryError.folderNotFound(game.folderPath)
        }
        let dir = AppPaths.backupsDir(for: game.id)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let base = (label?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? "snapshot_\(df.string(from: Date()))"
        let sanitized = base.replacingOccurrences(of: "/", with: "-")
        let destURL = dir.appendingPathComponent("\(sanitized).zip")

        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        p.arguments = ["-c", "-k", "--sequesterRsrc", sourcePath, destURL.path]
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else {
            throw LibraryError.zipExtractionFailed("ditto exit \(p.terminationStatus)")
        }

        let vals = try? destURL.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        return SaveSnapshot(
            url: destURL,
            date: vals?.contentModificationDate ?? Date(),
            sizeBytes: Int64(vals?.fileSize ?? 0)
        )
    }

    public static func restoreSnapshot(_ snapshot: SaveSnapshot, into game: GameProfile) throws {
        let sourcePath = AppPaths.expandTilde(game.folderPath)
        try FileManager.default.createDirectory(atPath: sourcePath, withIntermediateDirectories: true)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        p.arguments = ["-x", "-k", snapshot.url.path, sourcePath]
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else {
            throw LibraryError.zipExtractionFailed("ditto restore exit \(p.terminationStatus)")
        }
    }

    public static func deleteSnapshot(_ snapshot: SaveSnapshot) throws {
        try FileManager.default.removeItem(at: snapshot.url)
    }
}
