import XCTest
@testable import mDOSBOXCore

final class mDOSBOXCoreTests: XCTestCase {

    func testSizeLabelsFollowTheLanguageUnit() {
        let pack = AudioLibraryManager.catalog[0]
        Localization.shared.setLanguagePreference("en")
        XCTAssertEqual(pack.sizeLabel, "5.7 MB")
        Localization.shared.setLanguagePreference("fr")
        XCTAssertEqual(pack.sizeLabel, "5,7 Mo")
        Localization.shared.setLanguagePreference("system")
    }

    func testAllFourLocalesHaveIdenticalKeysAndAboutKeys() {
        let fr = Localization.shared.allKeys(for: "fr")
        let en = Localization.shared.allKeys(for: "en")
        let es = Localization.shared.allKeys(for: "es")
        let it = Localization.shared.allKeys(for: "it")

        XCTAssertFalse(fr.isEmpty, "La table fr.json doit être chargée")
        XCTAssertEqual(fr, en, "Différence de clés entre fr et en")
        XCTAssertEqual(fr, es, "Différence de clés entre fr et es")
        XCTAssertEqual(fr, it, "Différence de clés entre fr et it")

        let requiredAboutKeys = [
            "about.menu", "about.version", "about.tagline", "about.authors",
            "about.license", "about.disclaimer", "about.credit", "about.support",
            "upd.auto", "upd.check", "upd.err.signature", "hero.autoConfig"
        ]
        for key in requiredAboutKeys {
            XCTAssertTrue(fr.contains(key), "Clé obligatoire manquante : \(key)")
        }
    }

    func testGameDatabaseLoadsAndIdentifiesByFiles() throws {
        let db = GameDatabase.shared
        XCTAssertGreaterThanOrEqual(db.entries.count, 30)

        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("mdosbox-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        FileManager.default.createFile(atPath: tmp.appendingPathComponent("DOOM2.EXE").path, contents: Data())
        FileManager.default.createFile(atPath: tmp.appendingPathComponent("DOOM2.WAD").path, contents: Data())

        var game = GameProfile(title: "mon dossier", folderPath: tmp.path, executable: "")
        let match = db.applyAutoConfig(to: &game, hasMt32Roms: false)

        if case .exact(let entry, let usedFallback) = match {
            XCTAssertEqual(entry.id, "doom2")
            XCTAssertFalse(usedFallback)
            XCTAssertEqual(game.title, "DOOM II: Hell on Earth")
            XCTAssertEqual(game.studio, "id Software")
            XCTAssertEqual(game.year, 1994)
            XCTAssertEqual(game.executable, "DOOM2.EXE")
            XCTAssertEqual(game.soundCard, .sb16)
            XCTAssertEqual(game.midiSynth, .fluidsynth)
            XCTAssertEqual(game.cpuCore, .dynamic)
        } else {
            XCTFail("DOOM II devait être identifié exactement, reçu : \(match)")
        }
    }

    func testGameDatabaseMt32FallbackWhenRomsAbsent() throws {
        let db = GameDatabase.shared
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("mdosbox-mi2-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        FileManager.default.createFile(atPath: tmp.appendingPathComponent("MONKEY2.EXE").path, contents: Data())
        FileManager.default.createFile(atPath: tmp.appendingPathComponent("MONKEY2.000").path, contents: Data())

        var gameWithoutRoms = GameProfile(title: "MI2", folderPath: tmp.path)
        let matchNoRom = db.applyAutoConfig(to: &gameWithoutRoms, hasMt32Roms: false)
        if case .exact(let entry, let usedFallback) = matchNoRom {
            XCTAssertEqual(entry.id, "monkey2")
            XCTAssertTrue(usedFallback)
            XCTAssertEqual(gameWithoutRoms.midiSynth, .fluidsynth)
        } else {
            XCTFail("Monkey Island 2 devait être identifié")
        }

        var gameWithRoms = GameProfile(title: "MI2", folderPath: tmp.path)
        let matchWithRom = db.applyAutoConfig(to: &gameWithRoms, hasMt32Roms: true)
        if case .exact(_, let usedFallback) = matchWithRom {
            XCTAssertFalse(usedFallback)
            XCTAssertEqual(gameWithRoms.midiSynth, .mt32)
            XCTAssertEqual(gameWithRoms.cpuCycles, "6000")
        } else {
            XCTFail("Monkey Island 2 devait être identifié")
        }
    }

    func testGameDatabaseEngineFamilyFallback() throws {
        let db = GameDatabase.shared
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("mdosbox-dos4gw-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        FileManager.default.createFile(atPath: tmp.appendingPathComponent("DOS4GW.EXE").path, contents: Data())
        FileManager.default.createFile(atPath: tmp.appendingPathComponent("MYGAME.EXE").path, contents: Data())

        var game = GameProfile(title: "Inconnu 1995", folderPath: tmp.path, executable: "MYGAME.EXE")
        let match = db.applyAutoConfig(to: &game, hasMt32Roms: false)
        if case .engineFamily(let name, _, _) = match {
            XCTAssertTrue(name.contains("DOS/4GW"))
            XCTAssertEqual(game.ramMB, 32)
            XCTAssertEqual(game.cpuCore, .dynamic)
        } else {
            XCTFail("Le moteur DOS/4GW devait être détecté")
        }
    }

    func testConfGeneratorProducesValidSectionsAndMount() {
        let game = GameProfile(
            title: "Ultima VII: The Black Gate",
            studio: "Origin Systems",
            year: 1992,
            genre: "RPG",
            color: .lilac,
            folderPath: "/tmp/ULTIMA7",
            cdImagePath: "/tmp/ULTIMA7.CUE",
            executable: "ULTIMA7.COM",
            arguments: "",
            shader: .crtAuto,
            aspect: .authentic,
            soundCard: .sb16,
            midiSynth: .mt32,
            cpuCore: .normal,
            cpuArch: .i486dx2,
            cpuCycles: "18000",
            ramMB: 16,
            xms: true,
            ems: false
        )

        let text = ConfGenerator.generate(
            for: game,
            capturesDir: URL(fileURLWithPath: "/tmp/caps"),
            mt32RomsDir: URL(fileURLWithPath: "/tmp/roms"),
            soundfontURL: URL(fileURLWithPath: "/tmp/SC-55.sf2")
        )

        XCTAssertTrue(text.contains("shader            = crt-auto"))
        XCTAssertTrue(text.contains("window_size       = 1280x960"))
        XCTAssertTrue(text.contains("[capture]"))
        XCTAssertTrue(text.contains("ems               = false"))
        XCTAssertTrue(text.contains("mididevice        = mt32"))
        XCTAssertTrue(text.contains("cpu_cycles        = 18000"))
        XCTAssertTrue(text.contains("mount c \"/tmp/ULTIMA7\""))
        XCTAssertTrue(text.contains("imgmount d \"/tmp/ULTIMA7.CUE\" -t iso"))
        XCTAssertTrue(text.contains("ULTIMA7.COM"))
        XCTAssertTrue(text.contains("if errorlevel 1 pause"))

        let sections = ConfGenerator.parseSections(from: text)
        XCTAssertTrue(sections.contains(where: { $0.name == "[render]" }))
        XCTAssertTrue(sections.contains(where: { $0.name == "[capture]" }))
        XCTAssertTrue(sections.contains(where: { $0.name == "[autoexec]" }))
    }

    @MainActor
    func testDOSExecutableInspectorDistinguishesDOSvsWindowsPE() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("mdosbox-inspect-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        // 1. Vrai .EXE MS-DOS (en-tête MZ minimal)
        var mz = Data(repeating: 0, count: 64)
        mz[0] = 0x4D; mz[1] = 0x5A // "MZ"
        let dosExe = tmp.appendingPathComponent("GAME.EXE")
        try mz.write(to: dosExe)
        XCTAssertEqual(DOSExecutableInspector.inspect(fileURL: dosExe), .dosExe)

        // 2. Exécutable Windows PE32/PE64 ("MZ" + relocOffset 0x40 + e_lfanew 0x80 + "PE\0\0")
        var pe = Data(repeating: 0, count: 160)
        pe[0] = 0x4D; pe[1] = 0x5A
        pe[0x18] = 0x40
        pe[0x3C] = 0x80
        pe[0x80] = 0x50; pe[0x81] = 0x45; pe[0x82] = 0x00; pe[0x83] = 0x00 // "PE\0\0"
        let winExe = tmp.appendingPathComponent("Monkey2SE.exe")
        try pe.write(to: winExe)
        XCTAssertEqual(DOSExecutableInspector.inspect(fileURL: winExe), .windowsPE)
        XCTAssertFalse(DOSExecutableInspector.inspect(fileURL: winExe).isDOSCompatible)

        // 3. Exécutable Windows 16-bit NE
        var ne = Data(repeating: 0, count: 160)
        ne[0] = 0x4D; ne[1] = 0x5A
        ne[0x18] = 0x40
        ne[0x3C] = 0x80
        ne[0x80] = 0x4E; ne[0x81] = 0x45 // "NE"
        let win16 = tmp.appendingPathComponent("WIN31.EXE")
        try ne.write(to: win16)
        XCTAssertEqual(DOSExecutableInspector.inspect(fileURL: win16), .windowsNE)

        // 4. .COM et .BAT
        let com = tmp.appendingPathComponent("RUN.COM")
        let bat = tmp.appendingPathComponent("START.BAT")
        try Data([0xC3]).write(to: com)
        try Data("echo ok".utf8).write(to: bat)
        XCTAssertEqual(DOSExecutableInspector.inspect(fileURL: com), .dosCom)
        XCTAssertEqual(DOSExecutableInspector.inspect(fileURL: bat), .dosBat)

        // 5. Le scan classe les exécutables MS-DOS avant Windows PE
        let scanned = LibraryStore.scanExecutables(in: tmp.path)
        XCTAssertFalse(scanned.contains("Monkey2SE.exe"))
        XCTAssertEqual(scanned.first, "GAME.EXE")
    }

    func testConfGeneratorSubdirectoryAndBatchCallAndCoreAudioFallback() {
        let game = GameProfile(
            title: "Subdir Game",
            folderPath: "/tmp/MY GAME (1994)",
            executable: "GAME/START.BAT",
            arguments: "vga",
            midiSynth: .fluidsynth
        )
        // Aucun SoundFont -> repli automatique sur coreaudio (évite l'erreur default.sf2)
        let text = ConfGenerator.generate(
            for: game,
            capturesDir: URL(fileURLWithPath: "/tmp/caps"),
            mt32RomsDir: URL(fileURLWithPath: "/tmp/roms"),
            soundfontURL: nil
        )
        XCTAssertTrue(text.contains("mididevice        = coreaudio"))
        XCTAssertTrue(text.contains("cd GAME"))
        XCTAssertTrue(text.contains("call START.BAT vga"))
    }

    @MainActor
    func testRealDOSBoxStagingExecutionBattery() throws {
        guard let binaryURL = EngineManager.findBundledBinary() else {
            throw XCTSkip("Binaire DOSBox Staging embarqué absent pour le test d'intégration")
        }

        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("mdosbox-integ-\(UUID().uuidString)")
        let fakeHome = tmp.appendingPathComponent("home")
        try FileManager.default.createDirectory(
            at: fakeHome.appendingPathComponent("Library/Preferences"),
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: tmp) }

        // Programme MS-DOS 16 bits .COM réel : écrit "DOS_COM_OK" via INT 21h AH=09h puis exit 0
        let comBytes = Data([0xB4, 0x09, 0xBA, 0x0C, 0x01, 0xCD, 0x21, 0xB8, 0x00, 0x4C, 0xCD, 0x21]) + Data("DOS_COM_OK$".utf8)

        let scenarios: [(name: String, preset: HardwarePreset, subdir: String?, useBat: Bool)] = [
            ("auto_root_com", .auto, nil, false),
            ("vga_sb16_bat", .vgaSb16, nil, true),
            ("vga_mt32_subdir", .vgaMt32, "GAME", true),
            ("adlib_286_spaces", .adlib286, nil, true),
            ("pentium_sc55", .pentiumSc55, "BIN", false)
        ]

        for sc in scenarios {
            let gameDir = tmp.appendingPathComponent("JEU \(sc.name) (1994)")
            let exeDir = sc.subdir.map { gameDir.appendingPathComponent($0) } ?? gameDir
            try FileManager.default.createDirectory(at: exeDir, withIntermediateDirectories: true)

            try comBytes.write(to: exeDir.appendingPathComponent("HELLO.COM"))
            let batContent = "@echo off\r\nHELLO.COM > RESULT.TXT\r\n"
            try Data(batContent.utf8).write(to: exeDir.appendingPathComponent("RUN.BAT"))

            let relExe: String
            if sc.useBat {
                relExe = sc.subdir.map { "\($0)/RUN.BAT" } ?? "RUN.BAT"
            } else {
                relExe = sc.subdir.map { "\($0)/HELLO.COM" } ?? "HELLO.COM"
            }

            var profile = GameProfile(title: sc.name, folderPath: gameDir.path, executable: relExe)
            sc.preset.apply(to: &profile)
            // En test headless sans audio/vidéo matériel : pas de ROM MT-32, on vérifie le conf généré
            if profile.midiSynth == .mt32 { profile.midiSynth = .none }
            if profile.midiSynth == .fluidsynth { profile.midiSynth = .none }

            var confText = ConfGenerator.generate(
                for: profile,
                capturesDir: tmp.appendingPathComponent("caps_\(sc.name)"),
                mt32RomsDir: tmp.appendingPathComponent("roms"),
                soundfontURL: nil
            )
            // En headless dummy video, on utilise output = texture (le test valide tout le reste du .conf)
            confText = confText.replacingOccurrences(of: "output            = opengl", with: "output            = texture")

            let confURL = tmp.appendingPathComponent("\(sc.name).conf")
            try confText.write(to: confURL, atomically: true, encoding: .utf8)

            let p = Process()
            let pipe = Pipe()
            p.executableURL = binaryURL
            p.arguments = ["--noprimaryconf", "--nolocalconf", "--conf", confURL.path]
            p.currentDirectoryURL = gameDir
            var env = ProcessInfo.processInfo.environment
            env["HOME"] = fakeHome.path
            env["SDL_VIDEODRIVER"] = "dummy"
            env["SDL_AUDIODRIVER"] = "dummy"
            p.environment = env
            p.standardInput = FileHandle.nullDevice
            p.standardOutput = pipe
            p.standardError = pipe

            try p.run()
            let deadline = Date().addingTimeInterval(10.0)
            while p.isRunning && Date() < deadline {
                Thread.sleep(forTimeInterval: 0.05)
            }
            if p.isRunning {
                p.terminate()
                XCTFail("Timeout DOSBox Staging sur le scénario \(sc.name)")
                continue
            }

            let log = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            XCTAssertEqual(p.terminationStatus, 0, "Code sortie non nul sur \(sc.name):\n\(log)")
            XCTAssertFalse(log.contains("CONFIG: Deprecated"), "Clé dépréciée dans \(sc.name):\n\(log)")
            XCTAssertFalse(log.contains("CONFIG: No config section"), "Clé inconnue dans \(sc.name):\n\(log)")
            XCTAssertFalse(log.contains("Invalid 'cpu_cycles_protected'"), "Erreur cpu_cycles_protected dans \(sc.name):\n\(log)")
            XCTAssertFalse(log.contains("Could not open mapping file"), "Ressources ../Resources introuvables dans \(sc.name):\n\(log)")

            if sc.useBat {
                let resURL = exeDir.appendingPathComponent("RESULT.TXT")
                XCTAssertTrue(FileManager.default.fileExists(atPath: resURL.path), "RESULT.TXT absent pour \(sc.name)")
                let out = (try? String(contentsOf: resURL, encoding: .utf8)) ?? ""
                XCTAssertEqual(out, "DOS_COM_OK", "Sortie DOS inattendue pour \(sc.name)")
            }
        }
    }

    @MainActor
    func testLibraryStorePersistenceAndExecutableScan() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("mdosbox-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let gameDir = tmp.appendingPathComponent("MYGAME")
        try FileManager.default.createDirectory(at: gameDir, withIntermediateDirectories: true)
        var mz = Data(repeating: 0, count: 64)
        mz[0] = 0x4D; mz[1] = 0x5A
        try mz.write(to: gameDir.appendingPathComponent("SETUP.EXE"))
        try mz.write(to: gameDir.appendingPathComponent("DOS4GW.EXE"))
        try mz.write(to: gameDir.appendingPathComponent("PLAY.EXE"))

        let scanned = LibraryStore.scanExecutables(in: gameDir.path)
        XCTAssertEqual(scanned.first, "PLAY.EXE", "L'exécutable principal doit être trié avant SETUP.EXE et DOS4GW.EXE")

        let libURL = tmp.appendingPathComponent("library.json")
        let setURL = tmp.appendingPathComponent("settings.json")
        let store = LibraryStore(libraryURL: libURL, settingsURL: setURL)
        let g = GameProfile(title: "Test DOS", folderPath: gameDir.path, executable: "PLAY.EXE")
        store.addGame(g)

        let reloaded = LibraryStore(libraryURL: libURL, settingsURL: setURL)
        XCTAssertEqual(reloaded.games.count, 1)
        XCTAssertEqual(reloaded.games.first?.title, "Test DOS")
    }

    func testVersionCompare() {
        XCTAssertTrue(VersionCompare.isNewer("v1.2.0", than: "1.1.9"))
        XCTAssertTrue(VersionCompare.isNewer("1.0.1", than: "1.0.0"))
        XCTAssertFalse(VersionCompare.isNewer("1.0.0", than: "1.0.0"))
        XCTAssertFalse(VersionCompare.isNewer("0.9.9", than: "1.0.0"))
    }

    func testSierraResourceCfgRepairAndUltrasndAutoConfig() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("mdosbox-audio-\(UUID().uuidString)")
        let gkDir = tmp.appendingPathComponent("Gabriel Knight")
        let profilesDir = tmp.appendingPathComponent("profiles")
        try FileManager.default.createDirectory(at: gkDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: gkDir.appendingPathComponent("ULTRASND"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: profilesDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let origCfg = "directory = \\SIERRA\\GKCD\r\ncmd = GKCD\r\nmouseDrv = none\r\n"
        try origCfg.write(to: gkDir.appendingPathComponent("RESOURCE.CFG"), atomically: true, encoding: .utf8)
        for drv in ["VESA.DRV", "GENMIDI.DRV", "DACBLAST.DRV"] {
            try Data([0]).write(to: gkDir.appendingPathComponent(drv))
        }

        let game = GameProfile(
            title: "Gabriel Knight: Sins of the Fathers",
            folderPath: gkDir.path,
            executable: "SIERRA.EXE",
            soundCard: .sb16,
            midiSynth: .fluidsynth
        )

        let conf = ConfGenerator.generate(
            for: game,
            capturesDir: tmp.appendingPathComponent("caps"),
            mt32RomsDir: tmp.appendingPathComponent("roms"),
            soundfontURL: nil,
            profilesDir: profilesDir
        )

        XCTAssertTrue(conf.contains("gus               = true"))
        XCTAssertTrue(conf.contains("gusirq            = 5"))
        XCTAssertTrue(conf.contains("mount e \""))
        XCTAssertTrue(conf.contains("SIERRA.EXE E:\\RESOURCE.CFG"))

        // Vérifie que l'original n'a pas été modifié
        let unchanged = try String(contentsOf: gkDir.appendingPathComponent("RESOURCE.CFG"), encoding: .utf8)
        XCTAssertEqual(unchanged, origCfg)

        // Vérifie le fichier réparé dans profilesDir
        let safeID = String(game.id.uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(8))
        let repaired = try String(
            contentsOf: profilesDir.appendingPathComponent("sierra_\(safeID)/RESOURCE.CFG"),
            encoding: .utf8
        )
        XCTAssertTrue(repaired.contains("directory = ."))
        XCTAssertTrue(repaired.contains("videoDrv = VESA.DRV"))
        XCTAssertTrue(repaired.contains("soundDrv = GENMIDI.DRV"))
        XCTAssertTrue(repaired.contains("audioDrv = DACBLAST.DRV"))
    }

    @MainActor
    func testScanAndAutoConfigureFolderDetectsDosGamesAndSkipsWindowsPE() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("mdosbox-scan-\(UUID().uuidString)")
        let doomDir = tmp.appendingPathComponent("Doom2")
        let winDir = tmp.appendingPathComponent("WinOnly")
        try FileManager.default.createDirectory(at: doomDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: winDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        var mz = Data(repeating: 0, count: 64)
        mz[0] = 0x4D; mz[1] = 0x5A
        try mz.write(to: doomDir.appendingPathComponent("DOOM2.EXE"))
        try Data("IWAD".utf8).write(to: doomDir.appendingPathComponent("DOOM2.WAD"))

        var pe = Data(repeating: 0, count: 256)
        pe[0] = 0x4D; pe[1] = 0x5A; pe[0x18] = 0x40; pe[0x3C] = 0x80
        pe[0x80] = 0x50; pe[0x81] = 0x45
        try pe.write(to: winDir.appendingPathComponent("GAME.EXE"))

        let store = LibraryStore(
            libraryURL: tmp.appendingPathComponent("lib.json"),
            settingsURL: tmp.appendingPathComponent("set.json")
        )
        let added1 = store.scanAndAutoConfigureFolder(at: tmp, hasMt32Roms: false)
        XCTAssertEqual(added1, 1)
        XCTAssertEqual(store.games.first?.title, "DOOM II: Hell on Earth")

        // Second scan : aucun doublon
        let added2 = store.scanAndAutoConfigureFolder(at: tmp, hasMt32Roms: false)
        XCTAssertEqual(added2, 0)
        XCTAssertEqual(store.games.count, 1)

        // Vérifie les chemins de shaders personnalisés mDOSBOX
        XCTAssertEqual(GLShader.vgaRestore.dosboxValue, "mdosbox/vga-restore")
        XCTAssertEqual(GLShader.gouacheHdr.dosboxValue, "mdosbox/gouache-hdr")
        XCTAssertEqual(GLShader.hd2dLiving.dosboxValue, "mdosbox/hd2d-living")
        XCTAssertEqual(GLShader.gouacheHd2d.dosboxValue, "mdosbox/gouache-hd2d")
    }

    @MainActor
    func testRescanRemovesGamesWhoseFolderIsGone() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: root.appendingPathComponent("KEPT"), withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let store = LibraryStore(libraryURL: root.appendingPathComponent("library.json"),
                                 settingsURL: root.appendingPathComponent("settings.json"))
        store.games = ["KEPT", "GONE"].map {
            GameProfile(title: $0, folderPath: root.appendingPathComponent($0).path, executable: "A.EXE")
        } + [GameProfile(title: "OUTSIDE", folderPath: "/nowhere/OUTSIDE", executable: "A.EXE")]

        XCTAssertEqual(store.removeMissingGames(under: root.appendingPathComponent("unplugged")), 0)
        XCTAssertEqual(store.removeMissingGames(under: root), 1)
        XCTAssertEqual(store.games.map(\.title), ["KEPT", "OUTSIDE"])
    }

    // MARK: - Non-régressions

    private func tempDir(_ tag: String) throws -> URL {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("mdosbox-\(tag)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        return tmp
    }

    @MainActor
    func testRescanDoesNotAddTheDOSFolderItselfAsAGame() async throws {
        let tmp = try tempDir("rescan")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let dos = tmp.appendingPathComponent("DOS")
        let game = dos.appendingPathComponent("FREEGAME")
        try FileManager.default.createDirectory(at: game, withIntermediateDirectories: true)
        try Data([0xC3]).write(to: game.appendingPathComponent("PLAY.COM"))
        let store = LibraryStore(libraryURL: tmp.appendingPathComponent("library.json"),
                                 settingsURL: tmp.appendingPathComponent("settings.json"))
        let first = await store.scanAndAutoConfigureFolderAsync(at: dos, hasMt32Roms: false) { _ in }
        let second = await store.scanAndAutoConfigureFolderAsync(at: dos, hasMt32Roms: false) { _ in }
        XCTAssertEqual(first, 1)
        XCTAssertEqual(second, 0)
        XCTAssertEqual(store.games.count, 1)
    }

    @MainActor
    func testStretchAspectUsesValidDOSBoxValues() {
        let game = GameProfile(title: "X", folderPath: "/tmp/x", aspect: .stretch)
        let text = ConfGenerator.generate(for: game, capturesDir: URL(fileURLWithPath: "/tmp/c"),
                                          mt32RomsDir: URL(fileURLWithPath: "/tmp/r"), soundfontURL: nil)
        XCTAssertTrue(text.contains("aspect            = stretch"))
        XCTAssertFalse(text.contains("viewport          = stretch"))
    }

    func testUnknownGameKeepsTheDefaultShader() throws {
        let tmp = try tempDir("shader")
        defer { try? FileManager.default.removeItem(at: tmp) }
        try Data([0xC3]).write(to: tmp.appendingPathComponent("PLAY.COM"))
        var game = GameProfile(title: "zzz", folderPath: tmp.path, executable: "PLAY.COM", shader: .sharp)
        let match = GameDatabase.shared.applyAutoConfig(to: &game, hasMt32Roms: false)
        XCTAssertEqual(match, .genericBalanced)
        XCTAssertEqual(game.shader, .sharp)
    }

    @MainActor
    func testUnreadableLibraryIsKeptBeforeBeingOverwritten() throws {
        let tmp = try tempDir("broken")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let lib = tmp.appendingPathComponent("library.json")
        try Data("{ broken".utf8).write(to: lib)
        let store = LibraryStore(libraryURL: lib, settingsURL: tmp.appendingPathComponent("settings.json"))
        store.addGame(GameProfile(title: "New", folderPath: tmp.path))
        let kept = tmp.appendingPathComponent("library.json.unreadable")
        XCTAssertEqual(try? String(contentsOf: kept, encoding: .utf8), "{ broken")
    }

    @MainActor
    func testRegeneratingAHandEditedConfKeepsABackup() throws {
        let tmp = try tempDir("conf")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let store = LibraryStore(libraryURL: tmp.appendingPathComponent("library.json"),
                                 settingsURL: tmp.appendingPathComponent("settings.json"))
        var game = GameProfile(title: "Edited", folderPath: tmp.path)
        game.customConfOverride = true
        store.addGame(game)
        try AppPaths.ensureDirectories()
        let conf = AppPaths.confFile(for: game.id)
        let backup = conf.appendingPathExtension("bak")
        defer {
            try? FileManager.default.removeItem(at: conf)
            try? FileManager.default.removeItem(at: backup)
        }
        try "# by hand".write(to: conf, atomically: true, encoding: .utf8)
        game.customConfOverride = false
        store.updateGame(game)
        XCTAssertEqual(try? String(contentsOf: backup, encoding: .utf8), "# by hand")
    }

    @MainActor
    func testRelaunchingKeepsTheNewProcessTracked() async throws {
        let tmp = try tempDir("relaunch")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let fake = tmp.appendingPathComponent("dosbox")
        try "#!/bin/sh\nexec sleep 20\n".write(to: fake, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fake.path)
        var settings = AppSettings()
        settings.engineSource = .external
        settings.externalBinaryPath = fake.path
        let engine = EngineManager()
        let a = GameProfile(title: "A", folderPath: tmp.path)
        let b = GameProfile(title: "B", folderPath: tmp.path)
        engine.launch(game: a, settings: settings)
        engine.launch(game: b, settings: settings)
        try await Task.sleep(nanoseconds: 2_500_000_000)
        XCTAssertEqual(engine.runningGameID, b.id)
        XCTAssertTrue(engine.isBusy)
        engine.stopActiveProcess()
    }

    func testGenresAndCopySuffixFollowTheLanguage() {
        Localization.shared.setLanguagePreference("en")
        XCTAssertEqual(genreLabel("Aventure"), "Adventure")
        XCTAssertEqual(genreLabel("Point & click"), "Point & click")
        XCTAssertEqual(L("library.copyName", "Keen"), "Keen (copy)")
        Localization.shared.setLanguagePreference("system")
    }

    @MainActor
    func testSingleGameWithSubfolderProgramsIsScannedAsOneGame() async throws {
        let tmp = try tempDir("single")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let game = tmp.appendingPathComponent("FREEGAME")
        try FileManager.default.createDirectory(at: game.appendingPathComponent("UTILS"), withIntermediateDirectories: true)
        for f in ["PLAY.COM", "UTILS/TOOL.COM", "LEVEL1.DAT", "LEVEL2.DAT", "SOUND.DAT"] {
            try Data([0xC3]).write(to: game.appendingPathComponent(f))
        }
        let store = LibraryStore(libraryURL: tmp.appendingPathComponent("library.json"),
                                 settingsURL: tmp.appendingPathComponent("settings.json"))
        _ = await store.scanAndAutoConfigureFolderAsync(at: game, hasMt32Roms: false) { _ in }
        _ = await store.scanAndAutoConfigureFolderAsync(at: game, hasMt32Roms: false) { _ in }
        XCTAssertEqual(store.games.map(\.folderPath), [game.standardizedFileURL.path])
    }

    @MainActor
    func testCollectionWithALooseProgramStillListsItsSubfolders() async throws {
        let tmp = try tempDir("collection")
        defer { try? FileManager.default.removeItem(at: tmp) }
        for dir in ["ONE", "TWO"] {
            try FileManager.default.createDirectory(at: tmp.appendingPathComponent(dir), withIntermediateDirectories: true)
            try Data([0xC3]).write(to: tmp.appendingPathComponent("\(dir)/PLAY.COM"))
        }
        try Data([0xC3]).write(to: tmp.appendingPathComponent("LOOSE.COM"))
        let store = LibraryStore(libraryURL: tmp.appendingPathComponent("lib/library.json"),
                                 settingsURL: tmp.appendingPathComponent("lib/settings.json"))
        let added = await store.scanAndAutoConfigureFolderAsync(at: tmp, hasMt32Roms: false) { _ in }
        XCTAssertEqual(added, 2)
    }

    @MainActor
    func testStagedArchiveMovesToTheDOSFolderOnlyOnInstall() throws {
        let tmp = try tempDir("staging")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let staging = tmp.appendingPathComponent("staging")
        let dos = tmp.appendingPathComponent("DOS")
        let inner = staging.appendingPathComponent("game/GAME")
        try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dos.appendingPathComponent("game"), withIntermediateDirectories: true)
        try Data([0xC3]).write(to: inner.appendingPathComponent("PLAY.COM"))
        let installed = try LibraryStore.installExtracted(inner, from: staging, into: dos)
        XCTAssertEqual(installed.path, dos.appendingPathComponent("game-2/GAME").path)
        XCTAssertTrue(FileManager.default.fileExists(atPath: installed.appendingPathComponent("PLAY.COM").path))
    }
}
