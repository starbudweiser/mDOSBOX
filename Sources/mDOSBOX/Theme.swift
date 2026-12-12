import AppKit
import SwiftUI
import mDOSBOXCore

enum Theme {
    private static func nsRGB(_ hex: UInt32, alpha: CGFloat = 1.0) -> NSColor {
        NSColor(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255.0,
            green: CGFloat((hex >> 8) & 0xFF) / 255.0,
            blue: CGFloat(hex & 0xFF) / 255.0,
            alpha: alpha
        )
    }

    private static func dynamicNS(_ darkHex: UInt32, _ lightHex: UInt32, darkAlpha: CGFloat = 1.0, lightAlpha: CGFloat = 1.0) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark ? nsRGB(darkHex, alpha: darkAlpha) : nsRGB(lightHex, alpha: lightAlpha)
        }
    }

    private static func dynamic(_ darkHex: UInt32, _ lightHex: UInt32, darkAlpha: CGFloat = 1.0, lightAlpha: CGFloat = 1.0) -> Color {
        Color(nsColor: dynamicNS(darkHex, lightHex, darkAlpha: darkAlpha, lightAlpha: lightAlpha))
    }

    // Surfaces Flat Round (Sombre commun / Clair sable)
    static let bgNS = dynamicNS(0x131316, 0xECE3D0)
    static let bg = Color(nsColor: bgNS)
    static let mainBgNS = dynamicNS(0x1C1C1F, 0xF7F1E3)
    static let mainBg = Color(nsColor: mainBgNS)
    static let panelNS = dynamicNS(0x232327, 0xF7F1E3)
    static let panel = Color(nsColor: panelNS)
    static let card = dynamic(0x232327, 0xF7F1E3)
    static let cardAlt = dynamic(0x1C1C1F, 0xEFE7D3)
    static let field = dynamic(0x2C2C31, 0xE6DCC4)
    static let ctl = dynamic(0x2C2C31, 0xE1D6BD)
    static let ctlHover = dynamic(0x36363C, 0xD8CBAE)
    static let rowHover = dynamic(0x2C2C31, 0xE6DBC0)
    static let selected = dynamic(0x35353A, 0xDBCDAE)
    static let codeBg = dynamic(0x0C0C0E, 0xEFE7D3)

    // Filets
    static let borderNS = dynamicNS(0xFFFFFF, 0xD6C9AB, darkAlpha: 0.09, lightAlpha: 1.0)
    static let border = Color(nsColor: borderNS)
    static let borderSubtle = dynamic(0xFFFFFF, 0xE3D9C1, darkAlpha: 0.07, lightAlpha: 1.0)

    // Textes
    static let textNS = dynamicNS(0xF5F5F7, 0x2B2619)
    static let text = Color(nsColor: textNS)
    static let textStrongNS = dynamicNS(0xFFFFFF, 0x1C180E)
    static let textStrong = Color(nsColor: textStrongNS)
    static let textMutedNS = dynamicNS(0x98989F, 0x5C533D)
    static let textMuted = Color(nsColor: textMutedNS)

    // Accents (Sombre bleu pastel / Clair sable orange sable)
    static let accent = dynamic(0x84C2FF, 0xE78A4E)
    static let onAccent = dynamic(0x062847, 0x1C180E)
    static let accentText = dynamic(0x84C2FF, 0xA8501C)

    // Marque mDOSBOX (lettre m)
    static let brandMNS = dynamicNS(0xF59E0B, 0xC25E1A)
    static let brandM = Color(nsColor: brandMNS)

    // Statuts
    static let ok = dynamic(0x8EE6AD, 0x276038)
    static let warn = dynamic(0xF9CF87, 0x764B06)
    static let danger = dynamic(0xF79D9D, 0x9E2C1B)

    // Palette pastel officielle (pastilles & tuiles)
    static func pastelPair(_ color: PastelColor) -> (bg: Color, fg: Color) {
        switch color {
        case .coral: return (Color(nsColor: nsRGB(0xF79D9D)), Color(nsColor: nsRGB(0x4A1010)))
        case .cyan:  return (Color(nsColor: nsRGB(0x7DD3E8)), Color(nsColor: nsRGB(0x092C36)))
        case .peach: return (Color(nsColor: nsRGB(0xF9CF87)), Color(nsColor: nsRGB(0x422804)))
        case .lav:   return (Color(nsColor: nsRGB(0xB8A9FF)), Color(nsColor: nsRGB(0x20164D)))
        case .lilac: return (Color(nsColor: nsRGB(0xE2A8F8)), Color(nsColor: nsRGB(0x381147)))
        case .mint:  return (Color(nsColor: nsRGB(0x8EE6AD)), Color(nsColor: nsRGB(0x0E331C)))
        }
    }

    static func applyAppearance(_ mode: AppThemeMode) {
        switch mode {
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .auto:
            NSApp.appearance = nil
        }
    }
}

/// Affiche le nom « mDOSBOX » avec la lettre minuscule « m » colorée (règle Socle « Nom de l'appli »).
struct BrandNameText: View {
    let size: CGFloat
    let weight: Font.Weight

    init(size: CGFloat = 14, weight: Font.Weight = .bold) {
        self.size = size
        self.weight = weight
    }

    var body: some View {
        (Text("m").foregroundColor(Theme.brandM) + Text("DOSBOX").foregroundColor(Theme.text))
            .font(.system(size: size, weight: weight))
    }
}

enum BrandAttributed {
    static func colored(_ base: NSAttributedString) -> NSAttributedString {
        let mutable = NSMutableAttributedString(attributedString: base)
        let str = mutable.string as NSString
        var searchRange = NSRange(location: 0, length: str.length)
        while true {
            let found = str.range(of: "mDOSBOX", options: [], range: searchRange)
            if found.location == NSNotFound { break }
            let mRange = NSRange(location: found.location, length: 1)
            mutable.addAttribute(.foregroundColor, value: Theme.brandMNS, range: mRange)
            let nextLoc = found.location + found.length
            if nextLoc >= str.length { break }
            searchRange = NSRange(location: nextLoc, length: str.length - nextLoc)
        }
        return mutable
    }
}

/// Style de bouton plat centré Flat Round (jamais de contour coloré, centrage parfait).
struct FlatButtonStyle: ButtonStyle {
    enum Variant {
        case secondary
        case primary
        case danger
    }

    let variant: Variant
    let height: CGFloat
    let radius: CGFloat
    let horizontalPadding: CGFloat
    let fixedWidth: CGFloat?

    init(
        _ variant: Variant = .secondary,
        height: CGFloat = 26,
        radius: CGFloat = 9,
        horizontalPadding: CGFloat = 11,
        fixedWidth: CGFloat? = nil
    ) {
        self.variant = variant
        self.height = height
        self.radius = radius
        self.horizontalPadding = horizontalPadding
        self.fixedWidth = fixedWidth
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .lineLimit(1)
            .fixedSize(horizontal: fixedWidth == nil, vertical: false)
            .font(.system(size: height >= 32 ? 13 : 12, weight: variant == .primary ? .semibold : .medium))
            .foregroundStyle(foreground)
            .padding(.horizontal, fixedWidth == nil ? horizontalPadding : 0)
            .frame(width: fixedWidth, height: height)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(background(pressed: configuration.isPressed))
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }

    private var foreground: Color {
        switch variant {
        case .primary: return Theme.onAccent
        case .secondary: return Theme.text
        case .danger: return Theme.danger
        }
    }

    private func background(pressed: Bool) -> Color {
        switch variant {
        case .primary:
            return pressed ? Theme.accent.opacity(0.85) : Theme.accent
        case .secondary, .danger:
            return pressed ? Theme.ctlHover : Theme.ctl
        }
    }
}

extension View {
    func flatSurface(fill: Color = Theme.card, radius: CGFloat = 12, borderColor: Color = Theme.borderSubtle) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 0.5)
            )
    }

    func flatRoundSheet() -> some View {
        self
            .presentationBackground(Theme.mainBg)
            .presentationCornerRadius(26)
    }
}

extension NSWindow {
    func centerOnMouseScreen() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main ?? NSScreen.screens.first
        guard let v = screen?.visibleFrame else { return }
        let origin = NSPoint(
            x: round(v.midX - frame.width / 2),
            y: round(v.midY - frame.height / 2)
        )
        setFrameOrigin(origin)
    }

    func centerOnAppMainWindow() {
        if let host = NSApp.windows.first(where: { $0 !== self && $0.isVisible && $0.canBecomeMain }) {
            let f = host.frame
            setFrameOrigin(NSPoint(
                x: round(f.midX - frame.width / 2),
                y: round(f.midY - frame.height / 2)
            ))
            return
        }
        centerOnMouseScreen()
    }
}
