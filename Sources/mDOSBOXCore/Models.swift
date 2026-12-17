import Foundation

public enum PastelColor: String, Codable, CaseIterable, Identifiable, Sendable {
    case coral, cyan, peach, lav, lilac, mint
    public var id: String { rawValue }
}

public enum GLShader: String, Codable, CaseIterable, Identifiable, Sendable {
    case crtAuto
    case vgaRestore
    case gouacheHdr
    case hd2dLiving
    case gouacheHd2d
    case crtEasy
    case sharp
    case none

    public var id: String { rawValue }

    public var dosboxValue: String {
        switch self {
        case .crtAuto: return "crt-auto"
        case .vgaRestore: return "mdosbox/vga-restore"
        case .gouacheHdr: return "mdosbox/gouache-hdr"
        case .hd2dLiving: return "mdosbox/hd2d-living"
        case .gouacheHd2d: return "mdosbox/gouache-hd2d"
        case .crtEasy: return "crt/crt-easymode"
        case .sharp: return "sharp"
        case .none: return "none"
        }
    }

    public var localizationKey: String {
        switch self {
        case .crtAuto: return "shader.crtAuto"
        case .vgaRestore: return "shader.vgaRestore"
        case .gouacheHdr: return "shader.gouacheHdr"
        case .hd2dLiving: return "shader.hd2dLiving"
        case .gouacheHd2d: return "shader.gouacheHd2d"
        case .crtEasy: return "shader.crtEasy"
        case .sharp: return "shader.sharp"
        case .none: return "shader.none"
        }
    }
}

public enum AspectMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case authentic
    case integer
    case stretch

    public var id: String { rawValue }

    public var localizationKey: String {
        switch self {
        case .authentic: return "aspect.authentic"
        case .integer: return "aspect.integer"
        case .stretch: return "aspect.stretch"
        }
    }
}

public enum SoundCard: String, Codable, CaseIterable, Identifiable, Sendable {
    case sb16
    case sbpro2
    case adlib
    case gus
    case none

    public var id: String { rawValue }

    public var localizationKey: String {
        switch self {
        case .sb16: return "sound.sb16"
        case .sbpro2: return "sound.sbpro2"
        case .adlib: return "sound.adlib"
        case .gus: return "sound.gus"
        case .none: return "sound.none"
        }
    }

    public var shortTag: String {
        switch self {
        case .sb16: return "SB16"
        case .sbpro2: return "SB Pro"
        case .adlib: return "AdLib"
        case .gus: return "GUS"
        case .none: return "PC Spk"
        }
    }
}

public enum MidiSynth: String, Codable, CaseIterable, Identifiable, Sendable {
    case fluidsynth
    case mt32
    case coreaudio
    case none

    public var id: String { rawValue }

    public var localizationKey: String {
        switch self {
        case .fluidsynth: return "midi.fluidsynth"
        case .mt32: return "midi.mt32"
        case .coreaudio: return "midi.coreaudio"
        case .none: return "midi.none"
        }
    }

    public var shortTag: String? {
        switch self {
        case .fluidsynth: return "SC-55"
        case .mt32: return "MT-32"
        case .coreaudio: return "MIDI"
        case .none: return nil
        }
    }
}

public enum AudioFX: String, Codable, CaseIterable, Identifiable, Sendable {
    case medium
    case light
    case vintage
    case none

    public var id: String { rawValue }

    public var localizationKey: String {
        switch self {
        case .medium: return "fx.medium"
        case .light: return "fx.light"
        case .vintage: return "fx.vintage"
        case .none: return "fx.none"
        }
    }
}

public enum CPUCore: String, Codable, CaseIterable, Identifiable, Sendable {
    case dynamic
    case normal
    case auto

    public var id: String { rawValue }

    public var dosboxValue: String { rawValue }

    public var localizationKey: String {
        switch self {
        case .dynamic: return "core.dynamic"
        case .normal: return "core.normal"
        case .auto: return "core.auto"
        }
    }
}

public enum CPUArch: String, Codable, CaseIterable, Identifiable, Sendable {
    case pentium
    case i486dx2 = "486dx2"
    case i386dx = "386dx"
    case i286 = "286"

    public var id: String { rawValue }

    public var dosboxValue: String {
        switch self {
        case .pentium: return "pentium_mmx"
        case .i486dx2: return "486"
        case .i386dx: return "386"
        case .i286: return "386"
        }
    }

    public var localizationKey: String {
        switch self {
        case .pentium: return "arch.pentium"
        case .i486dx2: return "arch.486dx2"
        case .i386dx: return "arch.386dx"
        case .i286: return "arch.286"
        }
    }
}

public enum HardwarePreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto
    case vgaSb16
    case vgaMt32
    case adlib286
    case pentiumSc55

    public var id: String { rawValue }

    public var localizationKey: String {
        switch self {
        case .auto: return "preset.auto"
        case .vgaSb16: return "preset.vgaSb16"
        case .vgaMt32: return "preset.vgaMt32"
        case .adlib286: return "preset.adlib286"
        case .pentiumSc55: return "preset.pentiumSc55"
        }
    }

    public func apply(to game: inout GameProfile) {
        switch self {
        case .auto:
            game.shader = .crtAuto
            game.aspect = .authentic
            game.soundCard = .sb16
            game.midiSynth = .fluidsynth
            game.audioFx = .medium
            game.cpuCore = .dynamic
            game.cpuArch = .pentium
            game.cpuCycles = "max"
            game.ramMB = 16
            game.xms = true
            game.ems = true
        case .vgaSb16:
            game.shader = .crtAuto
            game.aspect = .authentic
            game.soundCard = .sb16
            game.midiSynth = .fluidsynth
            game.audioFx = .medium
            game.cpuCore = .normal
            game.cpuArch = .i486dx2
            game.cpuCycles = "15000"
            game.ramMB = 16
            game.xms = true
            game.ems = true
        case .vgaMt32:
            game.shader = .crtAuto
            game.aspect = .authentic
            game.soundCard = .sbpro2
            game.midiSynth = .mt32
            game.audioFx = .light
            game.cpuCore = .normal
            game.cpuArch = .i386dx
            game.cpuCycles = "8000"
            game.ramMB = 8
            game.xms = true
            game.ems = true
        case .adlib286:
            game.shader = .crtAuto
            game.aspect = .authentic
            game.soundCard = .adlib
            game.midiSynth = .none
            game.audioFx = .vintage
            game.cpuCore = .normal
            game.cpuArch = .i286
            game.cpuCycles = "3000"
            game.ramMB = 4
            game.xms = false
            game.ems = false
        case .pentiumSc55:
            game.shader = .sharp
            game.aspect = .authentic
            game.soundCard = .sb16
            game.midiSynth = .fluidsynth
            game.audioFx = .light
            game.cpuCore = .dynamic
            game.cpuArch = .pentium
            game.cpuCycles = "max"
            game.ramMB = 32
            game.xms = true
            game.ems = true
        }
    }
}

public enum LibraryFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case favorites
    case recent
    case mt32

    public var id: String { rawValue }
}

public enum AppThemeMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case light
    case dark
    case auto

    public var id: String { rawValue }
}

public enum RoundnessLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case soft
    case round
    case extra

    public var id: String { rawValue }

    public var cardRadius: CGFloat {
        switch self {
        case .soft: return 8
        case .round: return 12
        case .extra: return 18
        }
    }

    public var buttonRadius: CGFloat {
        switch self {
        case .soft: return 6
        case .round: return 9
        case .extra: return 13
        }
    }

    public var rowRadius: CGFloat {
        switch self {
        case .soft: return 7
        case .round: return 11
        case .extra: return 15
        }
    }
}

public enum EngineSource: String, Codable, CaseIterable, Identifiable, Sendable {
    case bundled
    case external

    public var id: String { rawValue }
}

public struct GameProfile: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var studio: String
    public var year: Int
    public var genre: String
    public var color: PastelColor
    public var folderPath: String
    public var cdImagePath: String?
    public var executable: String
    public var arguments: String
    public var shader: GLShader
    public var aspect: AspectMode
    public var fullscreen: Bool
    public var vsync: Bool
    public var soundCard: SoundCard
    public var midiSynth: MidiSynth
    public var audioFx: AudioFX
    public var volume: Int
    public var cpuCore: CPUCore
    public var cpuArch: CPUArch
    public var cpuCycles: String
    public var ramMB: Int
    public var xms: Bool
    public var ems: Bool
    public var isFavorite: Bool
    public var playtimeSeconds: Int
    public var lastPlayedAt: Date?
    public var createdAt: Date
    public var customConfOverride: Bool
    public var matchedDatabaseID: String?

    public init(
        id: UUID = UUID(),
        title: String,
        studio: String = "",
        year: Int = 1994,
        genre: String = "DOS",
        color: PastelColor = .cyan,
        folderPath: String,
        cdImagePath: String? = nil,
        executable: String = "",
        arguments: String = "",
        shader: GLShader = .crtAuto,
        aspect: AspectMode = .authentic,
        fullscreen: Bool = false,
        vsync: Bool = true,
        soundCard: SoundCard = .sb16,
        midiSynth: MidiSynth = .fluidsynth,
        audioFx: AudioFX = .medium,
        volume: Int = 85,
        cpuCore: CPUCore = .dynamic,
        cpuArch: CPUArch = .pentium,
        cpuCycles: String = "max",
        ramMB: Int = 16,
        xms: Bool = true,
        ems: Bool = true,
        isFavorite: Bool = false,
        playtimeSeconds: Int = 0,
        lastPlayedAt: Date? = nil,
        createdAt: Date = Date(),
        customConfOverride: Bool = false,
        matchedDatabaseID: String? = nil
    ) {
        self.id = id
        self.title = title
        self.studio = studio
        self.year = year
        self.genre = genre
        self.color = color
        self.folderPath = folderPath
        self.cdImagePath = cdImagePath
        self.executable = executable
        self.arguments = arguments
        self.shader = shader
        self.aspect = aspect
        self.fullscreen = fullscreen
        self.vsync = vsync
        self.soundCard = soundCard
        self.midiSynth = midiSynth
        self.audioFx = audioFx
        self.volume = volume
        self.cpuCore = cpuCore
        self.cpuArch = cpuArch
        self.cpuCycles = cpuCycles
        self.ramMB = ramMB
        self.xms = xms
        self.ems = ems
        self.isFavorite = isFavorite
        self.playtimeSeconds = playtimeSeconds
        self.lastPlayedAt = lastPlayedAt
        self.createdAt = createdAt
        self.customConfOverride = customConfOverride
        self.matchedDatabaseID = matchedDatabaseID
    }

    public var monogram: String {
        let words = title
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        if words.count >= 2 {
            let a = words[0].prefix(1)
            let b = words[1].prefix(1)
            return "\(a)\(b)".uppercased()
        }
        if let first = words.first {
            return String(first.prefix(2)).uppercased()
        }
        return "DS"
    }

    public var audioBadge: String {
        midiSynth.shortTag ?? soundCard.shortTag
    }

    public var ramDisplay: String {
        var parts: [String] = []
        if xms { parts.append("XMS") }
        if ems { parts.append("EMS") }
        let memType = parts.isEmpty ? "Conv." : parts.joined(separator: " + ")
        return "\(ramMB) \(L("unit.mb")) · \(memType)"
    }

    public var cyclesDisplay: String {
        let trimmed = cpuCycles.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed == "max" || trimmed == "auto" || trimmed.isEmpty {
            return "Auto (max 100 %)"
        }
        if let n = Int(trimmed) {
            let formatter = NumberFormatter()
            formatter.numberStyle = .decimal
            formatter.groupingSeparator = " "
            let str = formatter.string(from: NSNumber(value: n)) ?? trimmed
            return "\(str) cycles"
        }
        return cpuCycles
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var theme: AppThemeMode
    public var roundness: RoundnessLevel
    public var languageCode: String // "system", "fr", "en", "es", "it"
    public var defaultDOSFolder: String
    public var hideOnLaunch: Bool
    public var engineSource: EngineSource
    public var externalBinaryPath: String
    public var defaultShader: GLShader
    public var defaultFullscreen: Bool
    public var defaultSoundfontName: String
    public var autoUpdate: Bool

    public init(
        theme: AppThemeMode = .dark,
        roundness: RoundnessLevel = .round,
        languageCode: String = "system",
        defaultDOSFolder: String = AppPaths.defaultDOSFolder.path,
        hideOnLaunch: Bool = true,
        engineSource: EngineSource = .bundled,
        externalBinaryPath: String = "/opt/homebrew/bin/dosbox",
        defaultShader: GLShader = .crtAuto,
        defaultFullscreen: Bool = false,
        defaultSoundfontName: String = "",
        autoUpdate: Bool = true
    ) {
        self.theme = theme
        self.roundness = roundness
        self.languageCode = languageCode
        self.defaultDOSFolder = defaultDOSFolder
        self.hideOnLaunch = hideOnLaunch
        self.engineSource = engineSource
        self.externalBinaryPath = externalBinaryPath
        self.defaultShader = defaultShader
        self.defaultFullscreen = defaultFullscreen
        self.defaultSoundfontName = defaultSoundfontName
        self.autoUpdate = autoUpdate
    }
}

public struct MediaItem: Identifiable, Equatable, Sendable {
    public enum Kind: String, Sendable {
        case image
        case video
    }

    public let id: String
    public let url: URL
    public let name: String
    public let kind: Kind
    public let date: Date
    public let sizeBytes: Int64

    public init(url: URL, kind: Kind, date: Date, sizeBytes: Int64) {
        self.id = url.path
        self.url = url
        self.name = url.lastPathComponent
        self.kind = kind
        self.date = date
        self.sizeBytes = sizeBytes
    }
}

public struct SaveSnapshot: Identifiable, Equatable, Sendable {
    public let id: String
    public let url: URL
    public let name: String
    public let date: Date
    public let sizeBytes: Int64

    public init(url: URL, date: Date, sizeBytes: Int64) {
        self.id = url.path
        self.url = url
        self.name = url.deletingPathExtension().lastPathComponent
        self.date = date
        self.sizeBytes = sizeBytes
    }
}
