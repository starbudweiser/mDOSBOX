import XCTest
@testable import mDOSBOXCore

final class mDOSBOXCoreTests: XCTestCase {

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

        XCTAssertTrue(text.contains("glshader          = crt-auto"))
        XCTAssertTrue(text.contains("ems               = false"))
        XCTAssertTrue(text.contains("mididevice        = mt32"))
        XCTAssertTrue(text.contains("cpu_cycles        = 18000"))
        XCTAssertTrue(text.contains("mount c \"/tmp/ULTIMA7\""))
        XCTAssertTrue(text.contains("imgmount d \"/tmp/ULTIMA7.CUE\" -t iso"))
        XCTAssertTrue(text.contains("ULTIMA7.COM"))

        let sections = ConfGenerator.parseSections(from: text)
        XCTAssertTrue(sections.contains(where: { $0.name == "[render]" }))
        XCTAssertTrue(sections.contains(where: { $0.name == "[autoexec]" }))
    }

    @MainActor
    func testLibraryStorePersistenceAndExecutableScan() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("mdosbox-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let gameDir = tmp.appendingPathComponent("MYGAME")
        try FileManager.default.createDirectory(at: gameDir, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: gameDir.appendingPathComponent("SETUP.EXE").path, contents: Data())
        FileManager.default.createFile(atPath: gameDir.appendingPathComponent("DOS4GW.EXE").path, contents: Data())
        FileManager.default.createFile(atPath: gameDir.appendingPathComponent("PLAY.EXE").path, contents: Data())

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
}
