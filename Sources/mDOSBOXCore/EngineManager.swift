import Foundation

public struct EngineInfo: Equatable, Sendable {
    public let available: Bool
    public let source: EngineSource
    public let binaryURL: URL?
    public let version: String
    public let bundledAvailable: Bool
    public let bundledVersion: String

    public init(
        available: Bool = false,
        source: EngineSource = .bundled,
        binaryURL: URL? = nil,
        version: String = "",
        bundledAvailable: Bool = false,
        bundledVersion: String = ""
    ) {
        self.available = available
        self.source = source
        self.binaryURL = binaryURL
        self.version = version
        self.bundledAvailable = bundledAvailable
        self.bundledVersion = bundledVersion
    }
}

@MainActor
public final class EngineManager: ObservableObject {
    public static let shared = EngineManager()

    @Published public private(set) var info: EngineInfo = EngineInfo()
    @Published public private(set) var runningGameID: UUID?
    @Published public private(set) var isRunningPrompt: Bool = false
    @Published public private(set) var logsByGame: [UUID: [String]] = [:]
    @Published public private(set) var promptLogs: [String] = []
    @Published public private(set) var lastError: String?
    @Published public private(set) var mt32RomFiles: [String] = []
    @Published public private(set) var soundfontFiles: [URL] = []

    private var activeProcess: Process?
    private var activeSessionStart: Date?

    public var isBusy: Bool {
        activeProcess?.isRunning == true
    }

    public var hasMt32Roms: Bool {
        let upper = Set(mt32RomFiles.map { $0.uppercased() })
        let hasMt32 = upper.contains("MT32_CONTROL.ROM") && upper.contains("MT32_PCM.ROM")
        let hasCm32 = upper.contains("CM32L_CONTROL.ROM") && upper.contains("CM32L_PCM.ROM")
        return hasMt32 || hasCm32
    }

    public init() {}

    public func refresh(settings: AppSettings) {
        refreshAudioAssets()
        let bundled = Self.findBundledBinary()
        let bundledVer = bundled.flatMap { Self.readVersion(of: $0) } ?? ""

        let activeURL: URL?
        let activeSource: EngineSource
        if settings.engineSource == .external {
            let extPath = AppPaths.expandTilde(settings.externalBinaryPath)
            if !extPath.isEmpty && FileManager.default.isExecutableFile(atPath: extPath) {
                activeURL = URL(fileURLWithPath: extPath)
                activeSource = .external
            } else {
                activeURL = nil
                activeSource = .external
            }
        } else {
            if let b = bundled {
                activeURL = b
                activeSource = .bundled
            } else if let fallback = Self.findSystemBinary() {
                activeURL = fallback
                activeSource = .external
            } else {
                activeURL = nil
                activeSource = .bundled
            }
        }

        let ver: String
        if let u = activeURL {
            ver = (u == bundled && !bundledVer.isEmpty) ? bundledVer : (Self.readVersion(of: u) ?? "0.82")
        } else {
            ver = ""
        }

        info = EngineInfo(
            available: activeURL != nil,
            source: activeSource,
            binaryURL: activeURL,
            version: ver,
            bundledAvailable: bundled != nil,
            bundledVersion: bundledVer
        )
    }

    public func refreshAudioAssets() {
        try? AppPaths.ensureDirectories()
        let fm = FileManager.default
        if let items = try? fm.contentsOfDirectory(atPath: AppPaths.mt32RomsDir.path) {
            mt32RomFiles = items.filter { $0.lowercased().hasSuffix(".rom") }.sorted()
        } else {
            mt32RomFiles = []
        }

        if let urls = try? fm.contentsOfDirectory(at: AppPaths.soundfontsDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            soundfontFiles = urls
                .filter { $0.pathExtension.lowercased() == "sf2" }
                .sorted { $0.lastPathComponent.lowercased() < $1.lastPathComponent.lowercased() }
        } else {
            soundfontFiles = []
        }
    }

    public func selectedSoundfontURL(preferredName: String) -> URL? {
        if !preferredName.isEmpty,
           let match = soundfontFiles.first(where: { $0.lastPathComponent == preferredName }) {
            return match
        }
        return soundfontFiles.first
    }

    public func importMt32Roms(from urls: [URL]) throws {
        try AppPaths.ensureDirectories()
        let fm = FileManager.default
        for url in urls {
            let dest = AppPaths.mt32RomsDir.appendingPathComponent(url.lastPathComponent)
            if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
            try fm.copyItem(at: url, to: dest)
        }
        refreshAudioAssets()
    }

    public func importSoundfont(from url: URL) throws -> String {
        try AppPaths.ensureDirectories()
        let fm = FileManager.default
        let dest = AppPaths.soundfontsDir.appendingPathComponent(url.lastPathComponent)
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        try fm.copyItem(at: url, to: dest)
        refreshAudioAssets()
        return dest.lastPathComponent
    }

    public func syncConfFile(for game: GameProfile, settings: AppSettings) -> URL {
        try? AppPaths.ensureDirectories()
        let capturesDir = AppPaths.capturesDir(for: game.id)
        try? FileManager.default.createDirectory(at: capturesDir, withIntermediateDirectories: true)
        let confURL = AppPaths.confFile(for: game.id)
        if !game.customConfOverride || !FileManager.default.fileExists(atPath: confURL.path) {
            let sf2 = selectedSoundfontURL(preferredName: settings.defaultSoundfontName)
            let content = ConfGenerator.generate(
                for: game,
                capturesDir: capturesDir,
                mt32RomsDir: AppPaths.mt32RomsDir,
                soundfontURL: sf2
            )
            try? content.write(to: confURL, atomically: true, encoding: .utf8)
        }
        return confURL
    }

    public func readConfText(for game: GameProfile, settings: AppSettings) -> String {
        let url = syncConfFile(for: game, settings: settings)
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }

    public func writeCustomConfText(_ text: String, for gameID: UUID) throws {
        try AppPaths.ensureDirectories()
        let url = AppPaths.confFile(for: gameID)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    public func launch(
        game: GameProfile,
        settings: AppSettings,
        extraArgs: [String] = [],
        onFinish: (@MainActor (Int) -> Void)? = nil
    ) {
        lastError = nil
        refresh(settings: settings)
        guard let binaryURL = info.binaryURL else {
            lastError = L("err.engineMissing")
            return
        }

        let expandedFolder = AppPaths.expandTilde(game.folderPath)
        guard FileManager.default.fileExists(atPath: expandedFolder) else {
            lastError = L("err.folderMissing", game.folderPath)
            return
        }

        // Vérification binaire pré-lancement (évite de lancer un .EXE Windows PE dans DOSBox)
        let trimmedExe = game.executable.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedExe.isEmpty && !extraArgs.contains("-startmapper") {
            let exeURL = URL(fileURLWithPath: expandedFolder, isDirectory: true)
                .appendingPathComponent(trimmedExe.replacingOccurrences(of: "\\", with: "/"))
            if FileManager.default.fileExists(atPath: exeURL.path) {
                let fmt = DOSExecutableInspector.inspect(fileURL: exeURL)
                if fmt == .windowsPE {
                    lastError = L("err.windowsPE", trimmedExe)
                    return
                }
                if fmt == .windowsNE {
                    lastError = L("err.windowsNE", trimmedExe)
                    return
                }
            }
        }

        if isBusy { stopActiveProcess() }

        let confURL = syncConfFile(for: game, settings: settings)
        var args = ["--noprimaryconf", "--nolocalconf", "--conf", confURL.path]
        args.append(contentsOf: extraArgs)

        startProcess(
            binaryURL: binaryURL,
            arguments: args,
            workingDirectory: URL(fileURLWithPath: expandedFolder, isDirectory: true),
            gameID: game.id,
            isPrompt: false,
            onFinish: onFinish
        )
    }

    public func launchPrompt(settings: AppSettings, onFinish: (@MainActor () -> Void)? = nil) {
        lastError = nil
        refresh(settings: settings)
        guard let binaryURL = info.binaryURL else {
            lastError = L("err.engineMissing")
            return
        }

        if isBusy { stopActiveProcess() }

        try? AppPaths.ensureDirectories()
        let dosFolder = AppPaths.expandTilde(settings.defaultDOSFolder)
        try? FileManager.default.createDirectory(atPath: dosFolder, withIntermediateDirectories: true)
        let capturesDir = AppPaths.capturesRootDir.appendingPathComponent("prompt", isDirectory: true)
        try? FileManager.default.createDirectory(at: capturesDir, withIntermediateDirectories: true)

        let confURL = AppPaths.profilesDir.appendingPathComponent("prompt.conf")
        let sf2 = selectedSoundfontURL(preferredName: settings.defaultSoundfontName)
        let content = ConfGenerator.generatePromptConf(
            dosFolder: dosFolder,
            shader: settings.defaultShader,
            capturesDir: capturesDir,
            mt32RomsDir: AppPaths.mt32RomsDir,
            soundfontURL: sf2
        )
        try? content.write(to: confURL, atomically: true, encoding: .utf8)

        startProcess(
            binaryURL: binaryURL,
            arguments: ["--noprimaryconf", "--nolocalconf", "--conf", confURL.path],
            workingDirectory: URL(fileURLWithPath: dosFolder, isDirectory: true),
            gameID: nil,
            isPrompt: true,
            onFinish: { _ in onFinish?() }
        )
    }

    public func stopActiveProcess() {
        activeProcess?.terminate()
        activeProcess = nil
        runningGameID = nil
        isRunningPrompt = false
        try? FileManager.default.removeItem(at: AppPaths.busyPidFile)
    }

    public func clearLogs(for gameID: UUID) {
        logsByGame[gameID] = []
    }

    private func startProcess(
        binaryURL: URL,
        arguments: [String],
        workingDirectory: URL,
        gameID: UUID?,
        isPrompt: Bool,
        onFinish: (@MainActor (Int) -> Void)?
    ) {
        let p = Process()
        p.executableURL = binaryURL
        p.arguments = arguments
        p.currentDirectoryURL = workingDirectory

        // Ne surcharger XDG_DATA_DIRS que pour un binaire plat hors bundle .app
        var env = ProcessInfo.processInfo.environment
        let engineDir = binaryURL.deletingLastPathComponent()
        let isInsideAppBundle = engineDir.lastPathComponent == "MacOS"
        let resourcesDir = engineDir.appendingPathComponent("resources")
        if !isInsideAppBundle && FileManager.default.fileExists(atPath: resourcesDir.path) {
            env["XDG_DATA_DIRS"] = resourcesDir.path
        }
        p.environment = env

        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe

        let started = Date()
        activeProcess = p
        activeSessionStart = started
        runningGameID = gameID
        isRunningPrompt = isPrompt

        if let gid = gameID {
            let header = "\(Self.timestamp()) | Lancement : \(binaryURL.lastPathComponent) \(arguments.joined(separator: " "))"
            logsByGame[gid, default: []].append(header)
        } else {
            promptLogs.append("\(Self.timestamp()) | Invite C:\\> lancée")
        }

        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            let text = String(decoding: data, as: UTF8.self)
            let newLines = text.components(separatedBy: .newlines).filter { !$0.isEmpty }
            Task { @MainActor in
                guard let self else { return }
                if let gid = gameID {
                    self.logsByGame[gid, default: []].append(contentsOf: newLines)
                    if (self.logsByGame[gid]?.count ?? 0) > 400 {
                        self.logsByGame[gid]?.removeFirst((self.logsByGame[gid]?.count ?? 400) - 400)
                    }
                } else {
                    self.promptLogs.append(contentsOf: newLines)
                }
            }
        }

        p.terminationHandler = { [weak self] proc in
            pipe.fileHandleForReading.readabilityHandler = nil
            let elapsed = Int(Date().timeIntervalSince(started))
            let status = proc.terminationStatus
            Task { @MainActor in
                guard let self else { return }
                if let gid = gameID {
                    self.logsByGame[gid, default: []].append("\(Self.timestamp()) | Fin du processus (code \(status))")
                    if status != 0 {
                        self.lastError = L("err.dosboxExit", Int(status))
                    }
                }
                self.activeProcess = nil
                self.runningGameID = nil
                self.isRunningPrompt = false
                try? FileManager.default.removeItem(at: AppPaths.busyPidFile)
                onFinish?(elapsed)
            }
        }

        do {
            try p.run()
            try? "\(p.processIdentifier)".write(to: AppPaths.busyPidFile, atomically: true, encoding: .utf8)
        } catch {
            pipe.fileHandleForReading.readabilityHandler = nil
            activeProcess = nil
            runningGameID = nil
            isRunningPrompt = false
            lastError = L("err.launchFailed", error.localizedDescription)
        }
    }

    public static func findBundledBinary() -> URL? {
        let fm = FileManager.default
        let candidates: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent("dosbox-staging/MacOS/dosbox"),
            Bundle.main.resourceURL?.appendingPathComponent("dosbox-staging/dosbox"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("Resources/dosbox-staging/MacOS/dosbox"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("Resources/dosbox-staging/dosbox")
        ]
        for case let url? in candidates {
            if fm.isExecutableFile(atPath: url.path) {
                return url
            }
        }
        return nil
    }

    public static func findSystemBinary() -> URL? {
        let fm = FileManager.default
        let paths = [
            "/opt/homebrew/bin/dosbox",
            "/usr/local/bin/dosbox",
            "/Applications/DOSBox Staging.app/Contents/MacOS/dosbox"
        ]
        for p in paths where fm.isExecutableFile(atPath: p) {
            return URL(fileURLWithPath: p)
        }
        return nil
    }

    public static func readVersion(of binaryURL: URL) -> String? {
        // 0. Lecture instantanée depuis le fichier VERSION (voisin ou dossier parent de MacOS/)
        let versionCandidates = [
            binaryURL.deletingLastPathComponent().appendingPathComponent("VERSION"),
            binaryURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("VERSION")
        ]
        for versionFile in versionCandidates {
            if let raw = try? String(contentsOf: versionFile, encoding: .utf8) {
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            }
        }

        // 1. Lecture instantanée depuis Contents/Info.plist si dans un bundle .app
        let plistURL = binaryURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Info.plist")
        if let dict = NSDictionary(contentsOf: plistURL),
           let raw = dict["CFBundleShortVersionString"] as? String {
            if let range = raw.range(of: #"\d+\.\d+(\.\d+)?"#, options: .regularExpression) {
                return String(raw[range])
            }
            if !raw.isEmpty { return raw }
        }

        // 2. Fallback pour binaire externe (Homebrew) avec timeout 2 s
        let p = Process()
        let pipe = Pipe()
        p.executableURL = binaryURL
        p.arguments = ["--version"]
        var env = ProcessInfo.processInfo.environment
        env["SDL_VIDEODRIVER"] = "dummy"
        env["SDL_AUDIODRIVER"] = "dummy"
        p.environment = env
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = pipe
        p.standardError = pipe
        do {
            try p.run()
            let deadline = Date().addingTimeInterval(2.0)
            while p.isRunning && Date() < deadline {
                Thread.sleep(forTimeInterval: 0.05)
            }
            if p.isRunning {
                p.terminate()
                return nil
            }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let text = String(decoding: data, as: UTF8.self)
            for line in text.components(separatedBy: .newlines) {
                if let range = line.range(of: #"\d+\.\d+(\.\d+)?"#, options: .regularExpression) {
                    return String(line[range])
                }
            }
        } catch {
            return nil
        }
        return nil
    }

    private static func timestamp() -> String {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        return df.string(from: Date())
    }
}
