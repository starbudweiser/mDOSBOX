import AppKit
import SwiftUI
import mDOSBOXCore

@main
struct mDOSBOXApplication {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var mainWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var updateTimer: Timer?

    private let store = LibraryStore.shared
    private let engine = EngineManager.shared
    private let updater = Updater.shared

    private var isSilent: Bool {
        ProcessInfo.processInfo.arguments.contains("--silent")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = ProcessInfo.processInfo.arguments
        if let themeIdx = args.firstIndex(of: "--theme"), themeIdx + 1 < args.count {
            let val = args[themeIdx + 1].lowercased()
            if val == "light" { store.settings.theme = .light }
            else if val == "dark" { store.settings.theme = .dark }
        }
        if args.contains("--demo") && store.games.isEmpty {
            seedDemoLibrary()
        }

        if let pngURL = Bundle.main.url(forResource: "AppIcon", withExtension: "png"),
           let img = NSImage(contentsOf: pngURL) {
            NSApp.applicationIconImage = img
        }
        Theme.applyAppearance(store.settings.theme)
        NSApp.setActivationPolicy(isSilent ? .accessory : .regular)
        setupMainMenu()

        let w = makeMainWindow()
        mainWindow = w
        w.centerOnMouseScreen()

        if isSilent {
            w.orderBack(nil)
        } else {
            w.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }

        // Capture silencieuse pour vérification visuelle automatique (--capture <dir>)
        if let capIdx = args.firstIndex(of: "--capture"), capIdx + 1 < args.count {
            let outDir = URL(fileURLWithPath: args[capIdx + 1], isDirectory: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                self.captureWindows(to: outDir)
                NSApp.terminate(nil)
            }
            return
        }

        // Recherche quotidienne des mises à jour (jamais pendant un jeu ni en .dev)
        updater.tick(busy: engine.isBusy, autoUpdate: store.settings.autoUpdate)
        updateTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.updater.tick(busy: self.engine.isBusy, autoUpdate: self.store.settings.autoUpdate)
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine.stopActiveProcess()
    }

    private func makeMainWindow() -> NSWindow {
        let root = MainView(store: store, engine: engine) { [weak self] tab in
            self?.openSettings(tab: tab)
        }
        let hosting = NSHostingView(rootView: root)

        let minSize = NSSize(width: 1040, height: 620)
        var size = NSSize(width: 1200, height: 700)
        if let saved = UserDefaults.standard.string(forKey: "mainWindowSize") {
            let s = NSSizeFromString(saved)
            if s.width >= minSize.width, s.height >= minSize.height, s.width < 10_000, s.height < 10_000 {
                size = s
            }
        }
        let w = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        w.minSize = minSize
        w.title = "mDOSBOX"
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isMovableByWindowBackground = true
        w.backgroundColor = Theme.bgNS
        w.contentView = hosting
        w.setContentSize(size)
        // Mémorise la taille (hors plein écran) à chaque redimensionnement.
        NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification, object: w, queue: .main) { note in
            guard let win = note.object as? NSWindow, !win.styleMask.contains(.fullScreen) else { return }
            UserDefaults.standard.set(NSStringFromSize(win.contentRect(forFrameRect: win.frame).size), forKey: "mainWindowSize")
        }
        return w
    }

    @objc func openSettingsAction() {
        openSettings(tab: .general)
    }

    func openSettings(tab: SettingsTab = .general) {
        if let existing = settingsWindow {
            existing.close()
            settingsWindow = nil
        }
        let view = SettingsView(store: store, engine: engine, updater: updater, initialTab: tab)
        let hosting = NSHostingView(rootView: view)
        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 420),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        w.title = L("settings.title")
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.standardWindowButton(.miniaturizeButton)?.isHidden = true
        w.standardWindowButton(.zoomButton)?.isHidden = true
        w.backgroundColor = Theme.bgNS
        w.contentView = hosting
        let fitting = hosting.fittingSize
        w.setContentSize(NSSize(width: 640, height: max(300, fitting.height)))
        w.centerOnAppMainWindow()
        settingsWindow = w
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc func openAboutAction() {
        AboutWindow.show()
    }

    @objc func addGameAction() {
        NotificationCenter.default.post(name: .mdosboxAddGame, object: nil)
    }

    @objc func launchPromptAction() {
        NotificationCenter.default.post(name: .mdosboxLaunchPrompt, object: nil)
    }

    @objc func launchSelectedAction() {
        NotificationCenter.default.post(name: .mdosboxLaunchSelected, object: nil)
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // Menu application (nom normal sans couleur dans les menus déroulants, règle Socle)
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L("about.menu"), action: #selector(openAboutAction), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L("menu.settings"), action: #selector(openSettingsAction), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L("menu.quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        // Menu Fichier
        let fileItem = NSMenuItem()
        let fileMenu = NSMenu(title: L("menu.file"))
        fileMenu.addItem(withTitle: L("titlebar.add"), action: #selector(addGameAction), keyEquivalent: "n")
        fileMenu.addItem(withTitle: L("titlebar.prompt"), action: #selector(launchPromptAction), keyEquivalent: "t")
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: L("hero.launch"), action: #selector(launchSelectedAction), keyEquivalent: "r")
        fileItem.submenu = fileMenu
        mainMenu.addItem(fileItem)

        // Menu Édition standard (copier/coller dans les champs et l'éditeur .conf)
        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: L("menu.edit"))
        editMenu.addItem(withTitle: L("menu.undo"), action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: L("menu.cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: L("menu.copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: L("menu.paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: L("menu.selectAll"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        NSApp.mainMenu = mainMenu
    }

    private func seedDemoLibrary() {
        let demo: [GameProfile] = [
            GameProfile(title: "DOOM II: Hell on Earth", studio: "id Software", year: 1994, genre: "FPS", color: .coral, folderPath: "~/DOS/DOOM2", executable: "DOOM2.EXE", arguments: "-file SIGIL.WAD", shader: .crtAuto, soundCard: .sb16, midiSynth: .fluidsynth, cpuCore: .dynamic, cpuArch: .pentium, cpuCycles: "max", ramMB: 16, isFavorite: true, playtimeSeconds: 45600, lastPlayedAt: Date().addingTimeInterval(-86400)),
            GameProfile(title: "Monkey Island 2", studio: "LucasArts", year: 1991, genre: "Aventure", color: .cyan, folderPath: "~/DOS/MONKEY2", executable: "MONKEY2.EXE", arguments: "r", shader: .crtAuto, soundCard: .sbpro2, midiSynth: .mt32, cpuCore: .normal, cpuArch: .i386dx, cpuCycles: "6000", ramMB: 8, isFavorite: true, playtimeSeconds: 29700, lastPlayedAt: Date().addingTimeInterval(-259200)),
            GameProfile(title: "Dune II: Battle for Arrakis", studio: "Westwood Studios", year: 1992, genre: "Stratégie", color: .peach, folderPath: "~/DOS/DUNE2", executable: "DUNE2.EXE", shader: .sharp, soundCard: .sbpro2, midiSynth: .mt32, cpuCore: .normal, cpuArch: .i486dx2, cpuCycles: "12000", ramMB: 16, isFavorite: true, playtimeSeconds: 68700, lastPlayedAt: Date().addingTimeInterval(-400000)),
            GameProfile(title: "Prince of Persia", studio: "Brøderbund", year: 1990, genre: "Plateforme", color: .lav, folderPath: "~/DOS/PRINCE", executable: "PRINCE.EXE", arguments: "vga adlib", shader: .crtAuto, soundCard: .adlib, midiSynth: .none, cpuCore: .normal, cpuArch: .i286, cpuCycles: "3000", ramMB: 4, xms: false, ems: false, playtimeSeconds: 17400),
            GameProfile(title: "Ultima VII: The Black Gate", studio: "Origin Systems", year: 1992, genre: "RPG", color: .lilac, folderPath: "~/DOS/ULTIMA7", cdImagePath: "~/DOS/ULTIMA7.CUE", executable: "ULTIMA7.COM", shader: .crtAuto, soundCard: .sb16, midiSynth: .mt32, cpuCore: .normal, cpuArch: .i486dx2, cpuCycles: "18000", ramMB: 16, xms: true, ems: false, playtimeSeconds: 112800),
            GameProfile(title: "Theme Hospital", studio: "Bullfrog", year: 1997, genre: "Gestion", color: .mint, folderPath: "~/DOS/HOSPITAL", cdImagePath: "~/DOS/HOSPITAL.ISO", executable: "HOSPITAL.EXE", shader: .sharp, soundCard: .sb16, midiSynth: .fluidsynth, cpuCore: .dynamic, cpuArch: .pentium, cpuCycles: "max", ramMB: 32, playtimeSeconds: 54600)
        ]
        store.games = demo
        store.selectedGameID = demo.first?.id
    }

    private func captureWindows(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let themeTag = store.settings.theme == .light ? "light" : "dark"

        if let w = mainWindow, let superview = w.contentView?.superview {
            saveSnapshot(of: superview, to: dir.appendingPathComponent("main_\(themeTag).png"))
        }

        let about = AboutWindow.makeWindow()
        about.orderBack(nil)
        if let superview = about.contentView?.superview {
            saveSnapshot(of: superview, to: dir.appendingPathComponent("about_\(themeTag).png"))
        }
        about.close()
    }

    private func saveSnapshot(of view: NSView, to url: URL) {
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: url)
        }
    }
}
