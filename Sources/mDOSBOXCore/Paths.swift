import Foundation

public enum AppPaths {
    public static var isDev: Bool {
        if ProcessInfo.processInfo.arguments.contains("--dev") { return true }
        return Bundle.main.bundleIdentifier?.hasSuffix(".dev") == true
    }

    public static var appSupportFolderName: String {
        isDev ? "mDOSBOX Dev" : "mDOSBOX"
    }

    public static var baseDirectory: URL {
        if let override = ProcessInfo.processInfo.environment["MDOSBOX_DATA_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport.appendingPathComponent(appSupportFolderName, isDirectory: true)
    }

    public static var libraryFile: URL { baseDirectory.appendingPathComponent("library.json") }
    public static var settingsFile: URL { baseDirectory.appendingPathComponent("settings.json") }
    public static var profilesDir: URL { baseDirectory.appendingPathComponent("profiles", isDirectory: true) }
    public static var capturesRootDir: URL { baseDirectory.appendingPathComponent("captures", isDirectory: true) }
    public static var backupsRootDir: URL { baseDirectory.appendingPathComponent("backups", isDirectory: true) }
    public static var mt32RomsDir: URL { baseDirectory.appendingPathComponent("mt32-roms", isDirectory: true) }
    public static var soundfontsDir: URL { baseDirectory.appendingPathComponent("soundfonts", isDirectory: true) }
    public static var notesDir: URL { baseDirectory.appendingPathComponent("notes", isDirectory: true) }
    public static var busyPidFile: URL { baseDirectory.appendingPathComponent("busy.pid") }

    public static var defaultDOSFolder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("DOS", isDirectory: true)
    }

    public static func ensureDirectories() throws {
        let fm = FileManager.default
        for dir in [baseDirectory, profilesDir, capturesRootDir, backupsRootDir, mt32RomsDir, soundfontsDir, notesDir] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }

    public static func noteFile(for gameID: UUID) -> URL {
        notesDir.appendingPathComponent("\(gameID.uuidString.lowercased()).txt")
    }

    public static func confFile(for gameID: UUID) -> URL {
        profilesDir.appendingPathComponent("\(gameID.uuidString.lowercased()).conf")
    }

    public static func capturesDir(for gameID: UUID) -> URL {
        capturesRootDir.appendingPathComponent(gameID.uuidString.lowercased(), isDirectory: true)
    }

    public static func backupsDir(for gameID: UUID) -> URL {
        backupsRootDir.appendingPathComponent(gameID.uuidString.lowercased(), isDirectory: true)
    }

    public static func displayPath(_ rawPath: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if rawPath == home { return "~" }
        if rawPath.hasPrefix(home + "/") {
            return "~" + rawPath.dropFirst(home.count)
        }
        return rawPath
    }

    public static func expandTilde(_ rawPath: String) -> String {
        (rawPath as NSString).expandingTildeInPath
    }
}
