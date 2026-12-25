import AppKit
import Foundation
import mDOSBOXCore

/// Mise à jour automatique via GitHub Releases (modèle mBACKUP / DESKTOP MAC TOOLKIT).
@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()

    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(version: String)
        case downloading
        case failed(String)
    }

    static let repo = "starbudweiser/mDOSBOX"
    static let teamID = "35KLMK53PN"
    private let interval: TimeInterval = 24 * 3600

    @Published private(set) var state: State = .idle
    private var assetURL: URL?
    private var checking = false

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }

    var currentBuild: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }

    func tick(busy: Bool, autoUpdate: Bool) {
        guard !AppPaths.isDev else { return }
        let last = UserDefaults.standard.object(forKey: "updateLastCheck") as? Date ?? .distantPast
        var retryable = state == .idle || state == .upToDate
        if case .failed = state { retryable = true }
        if retryable, Date().timeIntervalSince(last) > interval, autoUpdate {
            // Horodaté avant l'essai : un échec ne relance pas une requête à chaque tick.
            UserDefaults.standard.set(Date(), forKey: "updateLastCheck")
            Task { await check() }
        }
        if autoUpdate, !busy, case .available = state {
            Task { await install(busy: busy) }
        }
    }

    func check() async {
        guard !checking, state != .downloading else { return }
        checking = true
        state = .checking
        defer { checking = false }

        do {
            var req = URLRequest(url: URL(string: "https://api.github.com/repos/\(Self.repo)/releases/latest")!)
            req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            req.timeoutInterval = 20
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = json["tag_name"] as? String else {
                throw UpdateError.noRelease
            }
            UserDefaults.standard.set(Date(), forKey: "updateLastCheck")
            guard VersionCompare.isNewer(tag, than: currentVersion) else {
                state = .upToDate
                return
            }
            let assets = json["assets"] as? [[String: Any]] ?? []
            let zip = assets.first { ($0["name"] as? String)?.hasSuffix(".zip") == true }
            guard let urlStr = zip?["browser_download_url"] as? String, let url = URL(string: urlStr) else {
                throw UpdateError.noRelease
            }
            assetURL = url
            state = .available(version: tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV")))
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func install(busy: Bool) async {
        guard case .available(let version) = state, let url = assetURL, !busy else { return }
        let appPath = Bundle.main.bundlePath
        let parent = (appPath as NSString).deletingLastPathComponent
        if appPath.contains("/AppTranslocation/") || !FileManager.default.isWritableFile(atPath: parent) {
            state = .failed(L("upd.err.location"))
            return
        }
        state = .downloading
        do {
            let work = FileManager.default.temporaryDirectory.appendingPathComponent("mDOSBOX-update-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            let (tmp, resp) = try await URLSession.shared.download(from: url)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.download }
            let zip = work.appendingPathComponent("update.zip")
            try FileManager.default.moveItem(at: tmp, to: zip)
            let out = work.appendingPathComponent("out")
            try await Self.run("/usr/bin/ditto", ["-x", "-k", zip.path, out.path])
            let app = out.appendingPathComponent("mDOSBOX.app")
            try await Self.verify(app)
            guard !EngineManager.shared.isBusy else {
                state = .available(version: version)
                return
            }
            try Self.swapAndRelaunch(new: app, work: work)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    enum UpdateError: LocalizedError {
        case noRelease, download, badSignature, badVersion
        var errorDescription: String? {
            switch self {
            case .noRelease: return L("upd.err.none")
            case .download: return L("upd.err.download")
            case .badSignature: return L("upd.err.signature")
            case .badVersion: return L("upd.err.version")
            }
        }
    }

    private static func verify(_ app: URL) async throws {
        try await run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path])
        let info = try await run("/usr/bin/codesign", ["-dv", "--verbose=2", app.path])
        guard info.contains("TeamIdentifier=\(teamID)") else { throw UpdateError.badSignature }
        guard let plist = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")),
              plist["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier,
              let v = plist["CFBundleShortVersionString"] as? String,
              VersionCompare.isNewer(v, than: Updater.shared.currentVersion) else {
            throw UpdateError.badVersion
        }
    }

    private static func swapAndRelaunch(new: URL, work: URL) throws {
        let target = Bundle.main.bundlePath
        let script = work.appendingPathComponent("swap.sh")
        let body = """
        #!/bin/sh
        while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.3; done
        # Copie à côté, puis échange : l'ancienne app part dans le dossier temporaire une fois la nouvelle prête.
        if /usr/bin/ditto "\(new.path)" "\(target).new" && mv "\(target)" "\(work.path)/ancienne.app"; then
            mv "\(target).new" "\(target)" || mv "\(work.path)/ancienne.app" "\(target)"
        fi
        /usr/bin/open -g "\(target)"
        rm -rf "\(work.path)"
        """
        try body.write(to: script, atomically: true, encoding: .utf8)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = [script.path]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        NSApp.terminate(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { exit(0) }
    }

    @discardableResult
    private static func run(_ exe: String, _ args: [String]) async throws -> String {
        try await withCheckedThrowingContinuation { cont in
            DispatchQueue.global().async {
                let p = Process()
                let pipe = Pipe()
                p.executableURL = URL(fileURLWithPath: exe)
                p.arguments = args
                p.standardOutput = pipe
                p.standardError = pipe
                do {
                    try p.run()
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    p.waitUntilExit()
                    let text = String(decoding: data, as: UTF8.self)
                    if p.terminationStatus == 0 {
                        cont.resume(returning: text)
                    } else {
                        cont.resume(throwing: exe.hasSuffix("codesign") ? UpdateError.badSignature : UpdateError.download)
                    }
                } catch {
                    cont.resume(throwing: error)
                }
            }
        }
    }
}
