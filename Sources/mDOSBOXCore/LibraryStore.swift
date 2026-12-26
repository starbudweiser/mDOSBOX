import Foundation

public enum LibraryError: LocalizedError {
    case zipExtractionFailed(String)
    case folderNotFound(String)

    public var errorDescription: String? {
        switch self {
        case .zipExtractionFailed(let detail): return L("err.zipExtract", detail)
        case .folderNotFound(let path): return L("err.folderMissing", path)
        }
    }
}

@MainActor
public final class LibraryStore: ObservableObject {
    public static let shared = LibraryStore()

    @Published public var games: [GameProfile] = []
    @Published public var settings: AppSettings = AppSettings()
    @Published public var selectedGameID: UUID?
    @Published public var filter: LibraryFilter = .all
    @Published public var searchQuery: String = ""

    private let libraryURL: URL
    private let settingsURL: URL

    public init(libraryURL: URL = AppPaths.libraryFile, settingsURL: URL = AppPaths.settingsFile) {
        self.libraryURL = libraryURL
        self.settingsURL = settingsURL
        try? AppPaths.ensureDirectories()
        load()
        repairExecutables()
    }

    /// Une seule fois : remplace un utilitaire ou un chargeur retenu à tort par le vrai lanceur.
    private func repairExecutables() {
        let key = "exeRepair2"
        guard libraryURL == AppPaths.libraryFile, !UserDefaults.standard.bool(forKey: key),
              games.allSatisfy({ FileManager.default.fileExists(atPath: AppPaths.expandTilde($0.folderPath)) })
        else { return }
        var repaired = false
        for i in games.indices {
            let name = (games[i].executable as NSString).lastPathComponent.lowercased()
            guard name == "pictview.exe" || name == "loader.exe" || name == "dos4gw.exe",
                  let best = Self.scanExecutables(in: games[i].folderPath).first,
                  best != games[i].executable else { continue }
            games[i].executable = best
            repaired = true
        }
        if repaired { saveLibrary() }
        UserDefaults.standard.set(true, forKey: key)
    }

    public var selectedGame: GameProfile? {
        guard let id = selectedGameID else { return filteredGames.first }
        return games.first(where: { $0.id == id })
    }

    public var filteredGames: [GameProfile] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return games.filter { g in
            switch filter {
            case .all: break
            case .favorites:
                if !g.isFavorite { return false }
            case .recent:
                if g.lastPlayedAt == nil { return false }
            case .mt32:
                if g.midiSynth != .mt32 { return false }
            }
            if !q.isEmpty {
                let hay = "\(g.title) \(g.genre) \(genreLabel(g.genre)) \(g.studio) \(g.executable)".lowercased()
                if !hay.contains(q) { return false }
            }
            return true
        }
    }

    public func count(for filter: LibraryFilter) -> Int {
        switch filter {
        case .all: return games.count
        case .favorites: return games.filter(\.isFavorite).count
        case .recent: return games.filter { $0.lastPlayedAt != nil }.count
        case .mt32: return games.filter { $0.midiSynth == .mt32 }.count
        }
    }

    public func load() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let data = try? Data(contentsOf: settingsURL) {
            if let decoded = try? decoder.decode(AppSettings.self, from: data) {
                settings = decoded
            } else {
                Self.keepUnreadable(settingsURL)
            }
        }
        Localization.shared.setLanguagePreference(settings.languageCode)

        if let data = try? Data(contentsOf: libraryURL) {
            if let decoded = try? decoder.decode([GameProfile].self, from: data) {
                games = decoded
                selectedGameID = games.first?.id
            } else {
                Self.keepUnreadable(libraryURL)
            }
        }
    }

    /// Un fichier illisible est mis de côté avant que la prochaine écriture ne l'écrase.
    private static func keepUnreadable(_ url: URL) {
        let copy = url.appendingPathExtension("unreadable")
        try? FileManager.default.removeItem(at: copy)
        try? FileManager.default.copyItem(at: url, to: copy)
    }

    public func saveLibrary() {
        try? AppPaths.ensureDirectories()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(games) {
            try? data.write(to: libraryURL, options: .atomic)
        }
    }

    public func saveSettings() {
        try? AppPaths.ensureDirectories()
        Localization.shared.setLanguagePreference(settings.languageCode)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(settings) {
            try? data.write(to: settingsURL, options: .atomic)
        }
    }

    public func addGame(_ game: GameProfile) {
        games.insert(game, at: 0)
        selectedGameID = game.id
        saveLibrary()
    }

    public func updateGame(_ game: GameProfile) {
        guard let idx = games.firstIndex(where: { $0.id == game.id }) else { return }
        if games[idx].customConfOverride && !game.customConfOverride { backupConf(for: game.id) }
        games[idx] = game
        saveLibrary()
    }

    public func removeGame(id: UUID) {
        games.removeAll(where: { $0.id == id })
        if selectedGameID == id {
            selectedGameID = filteredGames.first?.id ?? games.first?.id
        }
        try? FileManager.default.removeItem(at: AppPaths.confFile(for: id))
        saveLibrary()
    }

    /// Copie `<id>.conf.bak` d'un `.conf` modifié à la main, avant qu'il soit régénéré.
    private func backupConf(for gameID: UUID) {
        let conf = AppPaths.confFile(for: gameID)
        let backup = conf.appendingPathExtension("bak")
        guard FileManager.default.fileExists(atPath: conf.path) else { return }
        try? FileManager.default.removeItem(at: backup)
        try? FileManager.default.copyItem(at: conf, to: backup)
    }

    public func duplicateGame(id: UUID) {
        guard var copy = games.first(where: { $0.id == id }) else { return }
        copy.id = UUID()
        copy.title = L("library.copyName", copy.title)
        copy.createdAt = Date()
        copy.playtimeSeconds = 0
        copy.lastPlayedAt = nil
        copy.customConfOverride = false
        addGame(copy)
    }

    public func toggleFavorite(id: UUID) {
        guard let idx = games.firstIndex(where: { $0.id == id }) else { return }
        games[idx].isFavorite.toggle()
        saveLibrary()
    }

    public func recordSession(gameID: UUID, durationSeconds: Int) {
        guard let idx = games.firstIndex(where: { $0.id == gameID }) else { return }
        games[idx].playtimeSeconds += max(0, durationSeconds)
        games[idx].lastPlayedAt = Date()
        saveLibrary()
    }

    @discardableResult
    public func applyAutoConfig(for gameID: UUID, hasMt32Roms: Bool) -> AutoConfigMatch? {
        guard let idx = games.firstIndex(where: { $0.id == gameID }) else { return nil }
        var game = games[idx]
        if game.customConfOverride { backupConf(for: gameID) }
        let match = GameDatabase.shared.applyAutoConfig(to: &game, hasMt32Roms: hasMt32Roms)
        games[idx] = game
        saveLibrary()
        return match
    }

    /// Vrai si le dossier est lui-même un jeu : un programme DOS à la racine, entouré de fichiers de données.
    /// Un dossier de collection ne contient, lui, presque que des sous-dossiers.
    nonisolated static func isSingleGameFolder(_ url: URL) -> Bool {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else { return false }
        let files = items.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) != true }
        let programs: Set<String> = ["exe", "com", "bat"]
        let notData: Set<String> = programs.union(["txt", "nfo", "diz", "md", "pdf", "doc", "zip", "rar", "7z", "iso", "cue", "bin", "img", "jpg", "jpeg", "png"])
        let helpers: Set<String> = ["setup", "install", "config", "uninst", "uninstall", "readme", "lisezmoi"]
        let hasMain = files.contains { file in
            programs.contains(file.pathExtension.lowercased())
                && !helpers.contains(file.deletingPathExtension().lastPathComponent.lowercased())
                && DOSExecutableInspector.inspect(fileURL: file).isDOSCompatible
        }
        return hasMain && files.filter { !notData.contains($0.pathExtension.lowercased()) }.count >= 3
    }

    /// Scanne un dossier sélectionné (sous-dossiers ou jeu direct), ajoute tous les jeux MS-DOS
    /// compatibles détectés (en ignorant les binaires Windows PE/NE et les doublons) et applique Config Auto.
    @discardableResult
    public func scanAndAutoConfigureFolder(at rootURL: URL, hasMt32Roms: Bool) -> Int {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: rootURL.path, isDirectory: &isDir), isDir.boolValue else { return 0 }

        var knownPaths = Set(games.map { AppPaths.expandTilde($0.folderPath) })
        var candidateFolders: [URL] = []
        let rootIsGame = rootURL.standardizedFileURL.path != URL(fileURLWithPath: AppPaths.expandTilde(settings.defaultDOSFolder)).standardizedFileURL.path
            && Self.isSingleGameFolder(rootURL)

        if !rootIsGame, let children = try? fm.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            let subdirs = children
                .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
                .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
            for dir in subdirs {
                let name = dir.lastPathComponent
                if name.hasPrefix("_") || name.hasPrefix(".") { continue }
                let scanned = Self.scanExecutablesDetailed(in: dir.path)
                if scanned.contains(where: { $0.format.isDOSCompatible }) {
                    candidateFolders.append(dir)
                }
            }
        }

        // Si aucun sous-dossier de jeu trouvé, tester le dossier racine lui-même comme jeu unique
        if candidateFolders.isEmpty {
            let direct = Self.scanExecutablesDetailed(in: rootURL.path)
            if direct.contains(where: { $0.format.isDOSCompatible }) {
                candidateFolders.append(rootURL)
            }
        }

        var addedCount = 0
        for folder in candidateFolders {
            let canonical = folder.standardizedFileURL.path
            if knownPaths.contains(canonical) { continue }
            let scanned = Self.scanExecutablesDetailed(in: folder.path)
            guard let mainExe = scanned.first(where: { $0.format.isDOSCompatible }) else { continue }

            var profile = GameProfile(
                title: folder.lastPathComponent,
                folderPath: canonical,
                executable: mainExe.relativePath,
                shader: settings.defaultShader,
                fullscreen: settings.defaultFullscreen
            )
            _ = GameDatabase.shared.applyAutoConfig(to: &profile, hasMt32Roms: hasMt32Roms)
            games.append(profile)
            knownPaths.insert(canonical)
            addedCount += 1
        }

        if addedCount > 0 {
            if selectedGameID == nil { selectedGameID = games.first?.id }
            saveLibrary()
        }
        return addedCount
    }

    /// Retire les jeux situés sous `rootURL` dont le dossier n'existe plus (supprimé ou renommé).
    /// Sans effet si `rootURL` est illisible (disque débranché).
    @discardableResult
    public func removeMissingGames(under rootURL: URL) -> Int {
        let fm = FileManager.default
        let root = rootURL.standardizedFileURL.path
        guard (try? fm.contentsOfDirectory(atPath: root)) != nil else { return 0 }
        let prefix = root.hasSuffix("/") ? root : root + "/"
        let before = games.count
        games.removeAll { game in
            let path = URL(fileURLWithPath: AppPaths.expandTilde(game.folderPath)).standardizedFileURL.path
            return path.hasPrefix(prefix) && !fm.fileExists(atPath: path)
        }
        let removed = before - games.count
        if removed > 0 {
            if !games.contains(where: { $0.id == selectedGameID }) { selectedGameID = games.first?.id }
            saveLibrary()
        }
        return removed
    }

    /// Variante asynchrone non-bloquante : scanne en arrière-plan et ajoute chaque jeu
    /// détecté en temps réel sur le MainActor avec notification de progression.
    public func scanAndAutoConfigureFolderAsync(
        at rootURL: URL,
        hasMt32Roms: Bool,
        onProgress: @escaping @MainActor (String) -> Void
    ) async -> Int {
        let knownSnapshot = Set(games.map { AppPaths.expandTilde($0.folderPath) })
        let defaultShader = settings.defaultShader
        let defaultFullscreen = settings.defaultFullscreen
        let dosRoot = URL(fileURLWithPath: AppPaths.expandTilde(settings.defaultDOSFolder)).standardizedFileURL.path
        // Un dossier qui contient déjà des jeux connus reste une collection.
        let rootPrefix = rootURL.standardizedFileURL.path + "/"
        let holdsKnownGames = knownSnapshot.contains { $0.hasPrefix(rootPrefix) }

        let candidates: [(folder: URL, mainExe: String)] = await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: rootURL.path, isDirectory: &isDir), isDir.boolValue else { return [] }

            var found: [(URL, String)] = []
            // Un jeu déjà connu en sous-dossier : la racine est un dossier de jeux, pas un jeu.
            var hasKnownGame = false
            let rootIsGame = !holdsKnownGames && rootURL.standardizedFileURL.path != dosRoot
                && Self.isSingleGameFolder(rootURL)
            if !rootIsGame, let children = try? fm.contentsOfDirectory(
                at: rootURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) {
                let subdirs = children
                    .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
                    .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
                for dir in subdirs {
                    let name = dir.lastPathComponent
                    if name.hasPrefix("_") || name.hasPrefix(".") { continue }
                    let canonical = dir.standardizedFileURL.path
                    if knownSnapshot.contains(canonical) { hasKnownGame = true; continue }
                    await onProgress(name)
                    let scanned = Self.scanExecutablesDetailed(in: dir.path)
                    if let mainExe = scanned.first(where: { $0.format.isDOSCompatible }) {
                        found.append((dir, mainExe.relativePath))
                    }
                }
            }
            if found.isEmpty && !hasKnownGame {
                let canonical = rootURL.standardizedFileURL.path
                if !knownSnapshot.contains(canonical) {
                    await onProgress(rootURL.lastPathComponent)
                    let direct = Self.scanExecutablesDetailed(in: rootURL.path)
                    if let mainExe = direct.first(where: { $0.format.isDOSCompatible }) {
                        found.append((rootURL, mainExe.relativePath))
                    }
                }
            }
            return found
        }.value

        var addedCount = 0
        for item in candidates {
            let canonical = item.folder.standardizedFileURL.path
            if games.contains(where: { AppPaths.expandTilde($0.folderPath) == canonical }) { continue }
            var profile = GameProfile(
                title: item.folder.lastPathComponent,
                folderPath: canonical,
                executable: item.mainExe,
                shader: defaultShader,
                fullscreen: defaultFullscreen
            )
            _ = GameDatabase.shared.applyAutoConfig(to: &profile, hasMt32Roms: hasMt32Roms)
            games.append(profile)
            if selectedGameID == nil { selectedGameID = profile.id }
            addedCount += 1
            saveLibrary()
        }
        return addedCount
    }

    public func loadNotebookText(for gameID: UUID) -> String {
        let url = AppPaths.noteFile(for: gameID)
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }

    public func saveNotebookText(_ text: String, for gameID: UUID) {
        try? AppPaths.ensureDirectories()
        let url = AppPaths.noteFile(for: gameID)
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }

    /// Scanne un dossier DOS (jusqu'à profondeur 2) en identifiant le format binaire de chaque exécutable.
    nonisolated public static func scanExecutablesDetailed(in folderPath: String) -> [ScannedExecutable] {
        let expanded = AppPaths.expandTilde(folderPath)
        let root = URL(fileURLWithPath: expanded, isDirectory: true)
        let fm = FileManager.default
        guard fm.fileExists(atPath: root.path) else { return [] }

        let validExts: Set<String> = ["exe", "com", "bat"]
        let ignoredDirs: Set<String> = ["dosbox", "dosbox-0.74", "dosbox-staging", "__macosx", "_commonredist", "redist", "directx"]
        let secondaryNames: Set<String> = [
            "setup.exe", "setup.bat", "install.exe", "install.com", "install.bat",
            "setsound.exe", "sndsetup.exe", "sound.exe", "config.exe", "options.exe",
            "dos4gw.exe", "dos32a.exe", "uninst.exe", "uninstall.exe", "unins000.exe",
            "readme.bat", "lisezmoi.bat", "walkthru.bat", "sqcheck.bat",
            "dm.exe", "sersetup.exe", "ipxsetup.exe", "dwango.exe", "dwango.bat",
            "commit.exe", "setmain.exe", "tl.exe", "style.exe", "gravutil.exe",
            "allboot.exe", "bootmkr.exe", "cdplay.exe", "setmuse.exe", "imuse.exe",
            "helpme.exe", "dmod.exe", "eregcard.exe", "pcxview.exe", "vlist.exe",
            "dn2help.exe", "dn2hint.exe", "auddcomp.exe", "dcompaud.exe",
            "icreds.exe", "outro.exe", "visbios.com",
            "bootdisk.exe", "vesatest.exe", "gkcheck.bat", "intro.exe",
            "rdhelp.exe", "rampage.exe", "pictview.exe"
        ]
        // Scripts de lancement écrits pour le jeu : prioritaires sur les .EXE
        let launcherNames: Set<String> = ["go.bat"]

        var found: [ScannedExecutable] = []
        func walk(_ dir: URL, prefix: String, depth: Int) {
            guard depth <= 2,
                  let entries = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else { return }
            for item in entries {
                let name = item.lastPathComponent
                let rel = prefix.isEmpty ? name : "\(prefix)/\(name)"
                let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                if isDir {
                    let low = name.lowercased()
                    if depth < 2 && !ignoredDirs.contains(low) && !low.hasPrefix("dosbox") {
                        walk(item, prefix: rel, depth: depth + 1)
                    }
                } else {
                    let ext = item.pathExtension.lowercased()
                    if validExts.contains(ext) && !["dos4gw.exe", "dos32a.exe", "cwsdpmi.exe"].contains(name.lowercased()) {
                        let format = DOSExecutableInspector.inspect(fileURL: item)
                        found.append(ScannedExecutable(relativePath: rel, format: format))
                    }
                }
            }
        }
        walk(root, prefix: "", depth: 0)

        return found.sorted { a, b in
            // 1. Les exécutables MS-DOS compatibles passent TOUJOURS avant Windows PE/NE
            if a.format.isDOSCompatible != b.format.isDOSCompatible {
                return a.format.isDOSCompatible
            }
            // 2. Racine avant sous-dossiers
            let aDepth = a.relativePath.filter { $0 == "/" }.count
            let bDepth = b.relativePath.filter { $0 == "/" }.count
            if aDepth != bDepth { return aDepth < bDepth }

            // 3. Exécutables principaux avant SETUP / DOS4GW / INSTALL
            let aBase = URL(fileURLWithPath: a.relativePath).lastPathComponent.lowercased()
            let bBase = URL(fileURLWithPath: b.relativePath).lastPathComponent.lowercased()
            let aSec = secondaryNames.contains(aBase)
            let bSec = secondaryNames.contains(bBase)
            if aSec != bSec { return !aSec }

            let aLaunch = launcherNames.contains(aBase)
            let bLaunch = launcherNames.contains(bBase)
            if aLaunch != bLaunch { return aLaunch }

            let aIsExe = aBase.hasSuffix(".exe")
            let bIsExe = bBase.hasSuffix(".exe")
            if aIsExe != bIsExe { return aIsExe }
            return a.relativePath.lowercased() < b.relativePath.lowercased()
        }
    }

    /// Retourne les chemins relatifs des exécutables MS-DOS compatibles (ou tous en dernier recours).
    public static func scanExecutables(in folderPath: String) -> [String] {
        let detailed = scanExecutablesDetailed(in: folderPath)
        let dosOnly = detailed.filter { $0.format.isDOSCompatible }
        if !dosOnly.isEmpty {
            return dosOnly.map(\.relativePath)
        }
        return detailed.map(\.relativePath)
    }

    /// Déplace une archive extraite à part (`staging`) vers le dossier DOS et retourne le nouveau dossier du jeu.
    public static func installExtracted(_ folder: URL, from staging: URL, into destinationRoot: URL) throws -> URL {
        let fm = FileManager.default
        let stagingParts = staging.resolvingSymlinksInPath().pathComponents
        let parts = folder.resolvingSymlinksInPath().pathComponents
        guard parts.count > stagingParts.count, Array(parts.prefix(stagingParts.count)) == stagingParts else { return folder }
        let top = parts[stagingParts.count]
        try fm.createDirectory(at: destinationRoot, withIntermediateDirectories: true)
        var target = destinationRoot.appendingPathComponent(top, isDirectory: true)
        var suffix = 2
        while fm.fileExists(atPath: target.path) {
            target = destinationRoot.appendingPathComponent("\(top)-\(suffix)", isDirectory: true)
            suffix += 1
        }
        try fm.moveItem(at: staging.appendingPathComponent(top, isDirectory: true), to: target)
        return parts.dropFirst(stagingParts.count + 1).reduce(target) { $0.appendingPathComponent($1, isDirectory: true) }
    }

    /// Extrait une archive .ZIP dans `<defaultDOSFolder>/<nomArchive>/` sans modifier l'archive d'origine.
    public static func extractZipArchive(_ zipURL: URL, into destinationRoot: URL) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: destinationRoot, withIntermediateDirectories: true)
        let baseName = zipURL.deletingPathExtension().lastPathComponent
        var target = destinationRoot.appendingPathComponent(baseName, isDirectory: true)
        var suffix = 2
        while fm.fileExists(atPath: target.path) {
            target = destinationRoot.appendingPathComponent("\(baseName)-\(suffix)", isDirectory: true)
            suffix += 1
        }
        try fm.createDirectory(at: target, withIntermediateDirectories: true)

        let p = Process()
        let pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        p.arguments = ["-x", "-k", zipURL.path, target.path]
        p.standardOutput = pipe
        p.standardError = pipe
        try p.run()
        p.waitUntilExit()
        if p.terminationStatus != 0 {
            let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            try? fm.removeItem(at: target)
            throw LibraryError.zipExtractionFailed(out.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        if let contents = try? fm.contentsOfDirectory(at: target, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]),
           contents.count == 1,
           (try? contents[0].resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            return contents[0]
        }
        return target
    }
}
