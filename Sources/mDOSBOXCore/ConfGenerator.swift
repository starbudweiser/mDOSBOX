import Foundation

public struct ConfSection: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let lineCount: Int
    public let startLine: Int
}

public enum ConfGenerator {
    /// Génère un fichier `.conf` complet et valide pour DOSBox Staging à partir d'un GameProfile.
    public static func generate(
        for game: GameProfile,
        capturesDir: URL,
        mt32RomsDir: URL,
        soundfontURL: URL?
    ) -> String {
        var lines: [String] = []
        lines.append("# Généré par mDOSBOX pour \(game.title)")
        lines.append("")

        // [sdl]
        lines.append("[sdl]")
        lines.append("fullscreen        = \(game.fullscreen ? "true" : "false")")
        lines.append("windowresolution  = 1280x960")
        lines.append("output            = opengl")
        lines.append("vsync             = \(game.vsync ? "on" : "off")")
        lines.append("capture_mouse     = seamless middlerelease")
        lines.append("")

        // [dosbox]
        lines.append("[dosbox]")
        lines.append("machine           = svga_s3")
        lines.append("memsize           = \(max(1, min(64, game.ramMB)))")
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
        lines.append("glshader          = \(game.shader.dosboxValue)")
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
        } else {
            lines.append("cpu_cycles        = \(trimmedCycles)")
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

        // [midi]
        lines.append("[midi]")
        switch game.midiSynth {
        case .fluidsynth:
            lines.append("mididevice        = fluidsynth")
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

        // [gus]
        lines.append("[gus]")
        lines.append("gus               = \(game.soundCard == .gus ? "true" : "false")")
        lines.append("")

        // [joystick]
        lines.append("[joystick]")
        lines.append("joysticktype      = auto")
        lines.append("timed             = true")
        lines.append("")

        // [autoexec]
        lines.append("[autoexec]")
        let volClamped = max(0, min(100, game.volume))
        if volClamped != 100 {
            lines.append("mixer master \(volClamped):\(volClamped) /noshow")
        }
        let expandedFolder = AppPaths.expandTilde(game.folderPath)
        lines.append("mount c \"\(expandedFolder)\"")
        if let cdPath = game.cdImagePath, !cdPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let expandedCD = AppPaths.expandTilde(cdPath)
            lines.append("imgmount d \"\(expandedCD)\" -t iso")
        }
        lines.append("c:")
        let exe = game.executable.trimmingCharacters(in: .whitespacesAndNewlines)
        if !exe.isEmpty {
            let args = game.arguments.trimmingCharacters(in: .whitespacesAndNewlines)
            if args.isEmpty {
                lines.append(exe)
            } else {
                lines.append("\(exe) \(args)")
            }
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
            "fullscreen        = false",
            "windowresolution  = 1280x960",
            "output            = opengl",
            "vsync             = on",
            "",
            "[dosbox]",
            "capture_dir       = \(capturesDir.path)",
            "",
            "[render]",
            "glshader          = \(shader.dosboxValue)",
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
