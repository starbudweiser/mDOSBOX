import Foundation

public struct ConfSection: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let lineCount: Int
    public let startLine: Int
}

public enum ConfGenerator {
    /// Génère un fichier `.conf` 100 % conforme à DOSBox Staging 0.83+ (zéro clé dépréciée, zéro erreur).
    public static func generate(
        for game: GameProfile,
        capturesDir: URL,
        mt32RomsDir: URL,
        soundfontURL: URL?,
        profilesDir: URL = AppPaths.profilesDir
    ) -> String {
        var lines: [String] = []
        lines.append("# Généré par mDOSBOX pour \(game.title)")
        lines.append("")

        // [sdl]
        lines.append("[sdl]")
        lines.append("output            = opengl")
        lines.append("fullscreen        = \(game.fullscreen ? "true" : "false")")
        lines.append("window_size       = 1280x960")
        lines.append("vsync             = \(game.vsync ? "on" : "off")")
        lines.append("")

        // [mouse]
        lines.append("[mouse]")
        lines.append("mouse_capture     = onclick")
        lines.append("mouse_middle_release = on")
        lines.append("")

        // [dosbox]
        lines.append("[dosbox]")
        lines.append("machine           = svga_s3")
        lines.append("memsize           = \(max(1, min(64, game.ramMB)))")
        lines.append("")

        // [capture]
        lines.append("[capture]")
        lines.append("capture_dir       = \(capturesDir.path)")
        lines.append("")

        // [dos]
        lines.append("[dos]")
        lines.append("xms               = \(game.xms ? "true" : "false")")
        lines.append("ems               = \(game.ems ? "true" : "false")")
        lines.append("umb               = true")
        lines.append("")

        // [render]
        lines.append("[render]")
        lines.append("shader            = \(game.shader.dosboxValue)")
        switch game.aspect {
        case .authentic:
            lines.append("aspect            = true")
            lines.append("integer_scaling   = off")
            lines.append("viewport          = fit")
        case .integer:
            lines.append("aspect            = true")
            lines.append("integer_scaling   = auto")
            lines.append("viewport          = fit")
        case .stretch:
            lines.append("aspect            = false")
            lines.append("integer_scaling   = off")
            lines.append("viewport          = stretch")
        }
        lines.append("")

        // [cpu]
        lines.append("[cpu]")
        lines.append("core              = \(game.cpuCore.dosboxValue)")
        lines.append("cputype           = \(game.cpuArch.dosboxValue)")
        let trimmedCycles = game.cpuCycles.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedCycles.isEmpty || trimmedCycles.lowercased() == "max" || trimmedCycles.lowercased() == "auto" {
            lines.append("cpu_cycles        = max")
            lines.append("cpu_cycles_protected = auto")
        } else {
            lines.append("cpu_cycles        = \(trimmedCycles)")
            lines.append("cpu_cycles_protected = auto")
        }
        lines.append("")

        // [mixer]
        lines.append("[mixer]")
        lines.append("rate              = 48000")
        switch game.audioFx {
        case .medium:
            lines.append("reverb            = medium")
            lines.append("chorus            = normal")
            lines.append("crossfeed         = light")
        case .light:
            lines.append("reverb            = small")
            lines.append("chorus            = light")
            lines.append("crossfeed         = light")
        case .vintage:
            lines.append("reverb            = tiny")
            lines.append("chorus            = off")
            lines.append("crossfeed         = off")
        case .none:
            lines.append("reverb            = off")
            lines.append("chorus            = off")
            lines.append("crossfeed         = off")
        }
        lines.append("")

        // [midi] — Si FluidSynth choisi mais aucun .sf2 installé, repli automatique sur CoreAudio natif macOS
        lines.append("[midi]")
        switch game.midiSynth {
        case .fluidsynth:
            if soundfontURL != nil {
                lines.append("mididevice        = fluidsynth")
            } else {
                lines.append("mididevice        = coreaudio")
            }
        case .mt32:
            lines.append("mididevice        = mt32")
        case .coreaudio:
            lines.append("mididevice        = coreaudio")
        case .none:
            lines.append("mididevice        = none")
        }
        lines.append("")

        // [fluidsynth]
        if let sf2 = soundfontURL {
            lines.append("[fluidsynth]")
            lines.append("soundfont         = \(sf2.path)")
            lines.append("")
        }

        // [mt32]
        lines.append("[mt32]")
        lines.append("model             = auto")
        lines.append("romdir            = \(mt32RomsDir.path)")
        lines.append("")

        // [sblaster]
        lines.append("[sblaster]")
        switch game.soundCard {
        case .sb16:
            lines.append("sbtype            = sb16")
            lines.append("oplmode           = auto")
        case .sbpro2:
            lines.append("sbtype            = sbpro2")
            lines.append("oplmode           = opl3")
        case .adlib:
            lines.append("sbtype            = none")
            lines.append("oplmode           = opl2")
        case .gus:
            lines.append("sbtype            = sb16")
            lines.append("oplmode           = auto")
        case .none:
            lines.append("sbtype            = none")
            lines.append("oplmode           = none")
        }
        lines.append("")

        let expandedFolder = AppPaths.expandTilde(game.folderPath)
        let gameFolderURL = URL(fileURLWithPath: expandedFolder, isDirectory: true)
        let midiAvailable = game.midiSynth != .none
        let doctor = DOSDoctor.diagnoseAndPrepare(
            gameFolder: gameFolderURL,
            executable: game.executable,
            midiAvailable: midiAvailable,
            profilesDir: profilesDir,
            gameID: game.id,
            dryRun: false
        )
        let enableGus = game.soundCard == .gus || doctor.enableGus

        // [gus]
        lines.append("[gus]")
        lines.append("gus               = \(enableGus ? "true" : "false")")
        if enableGus {
            lines.append("gusbase           = 240")
            lines.append("gusirq            = 5")
            lines.append("gusdma            = 3")
            lines.append("ultradir          = C:\\ULTRASND")
        }
        lines.append("")

        // [joystick]
        lines.append("[joystick]")
        lines.append("joysticktype      = auto")
        lines.append("timed             = true")
        lines.append("")

        let sierraCfgDir = doctor.sierraCfgDir

        // [autoexec]
        lines.append("[autoexec]")
        let volClamped = max(0, min(100, game.volume))
        if volClamped != 100 {
            lines.append("mixer master \(volClamped):\(volClamped) /noshow")
        }
        lines.append("mount c \"\(expandedFolder)\"")
        if let cdPath = game.cdImagePath, !cdPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let expandedCD = AppPaths.expandTilde(cdPath)
            lines.append("imgmount d \"\(expandedCD)\" -t iso")
        } else if let autoCD = doctor.cdImageURL {
            lines.append("imgmount d \"\(autoCD.path)\" -t iso")
        }
        if let cfgDir = sierraCfgDir {
            lines.append("mount e \"\(cfgDir.path)\"")
        }
        lines.append("c:")
        if enableGus {
            lines.append("set ULTRASND=240,3,3,5,5")
            lines.append("set ULTRADIR=C:\\ULTRASND")
        }

        let rawExe = game.executable
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\", with: "/")
        if !rawExe.isEmpty {
            let components = rawExe.split(separator: "/").map(String.init)
            let exeFile: String
            if components.count > 1 {
                let subdir = components.dropLast().joined(separator: "\\")
                if subdir.contains(" ") {
                    lines.append("cd \"\(subdir)\"")
                } else {
                    lines.append("cd \(subdir)")
                }
                exeFile = components.last ?? rawExe
            } else {
                exeFile = rawExe
            }

            let rawArgs = game.arguments.trimmingCharacters(in: .whitespacesAndNewlines)
            let args = rawArgs.isEmpty && sierraCfgDir != nil ? "E:\\RESOURCE.CFG" : rawArgs
            let isBatch = exeFile.lowercased().hasSuffix(".bat")
            let prefix = isBatch ? "call " : ""
            if args.isEmpty {
                lines.append("\(prefix)\(exeFile)")
            } else {
                lines.append("\(prefix)\(exeFile) \(args)")
            }
            lines.append("if errorlevel 1 pause")
            lines.append("exit")
        }

        return lines.joined(separator: "\n") + "\n"
    }

    /// Génère une configuration minimale pour ouvrir directement l'invite C:\> dans le dossier DOS par défaut.
    public static func generatePromptConf(
        dosFolder: String,
        shader: GLShader,
        capturesDir: URL,
        mt32RomsDir: URL,
        soundfontURL: URL?
    ) -> String {
        var lines: [String] = [
            "# Invite C:\\> générée par mDOSBOX",
            "",
            "[sdl]",
            "output            = opengl",
            "fullscreen        = false",
            "window_size       = 1280x960",
            "vsync             = on",
            "",
            "[mouse]",
            "mouse_capture     = onclick",
            "",
            "[capture]",
            "capture_dir       = \(capturesDir.path)",
            "",
            "[render]",
            "shader            = \(shader.dosboxValue)",
            "aspect            = true",
            "",
            "[mt32]",
            "romdir            = \(mt32RomsDir.path)",
            ""
        ]
        if let sf2 = soundfontURL {
            lines.append("[fluidsynth]")
            lines.append("soundfont         = \(sf2.path)")
            lines.append("")
        }
        let expanded = AppPaths.expandTilde(dosFolder)
        lines.append("[autoexec]")
        lines.append("mount c \"\(expanded)\"")
        lines.append("c:")
        return lines.joined(separator: "\n") + "\n"
    }

    /// Parse les sections `[section]` d'un texte `.conf` pour la navigation dans l'éditeur.
    public static func parseSections(from text: String) -> [ConfSection] {
        let allLines = text.components(separatedBy: .newlines)
        var sections: [(name: String, start: Int, count: Int)] = []

        for (idx, rawLine) in allLines.enumerated() {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") && trimmed.count > 2 {
                sections.append((name: trimmed, start: idx, count: 0))
            } else if !trimmed.isEmpty && !trimmed.hasPrefix("#") {
                if !sections.isEmpty {
                    sections[sections.count - 1].count += 1
                }
            }
        }

        return sections.map {
            ConfSection(id: "\($0.name)-\($0.start)", name: $0.name, lineCount: $0.count, startLine: $0.start)
        }
    }
}
