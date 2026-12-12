import AppKit
import mDOSBOXCore

private final class DynamicFillView: NSView {
    let fill: NSColor
    init(_ fill: NSColor) {
        self.fill = fill
        super.init(frame: .zero)
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = fill.cgColor
        }
    }
    override func viewDidChangeEffectiveAppearance() {
        needsDisplay = true
    }
}

/// Fenêtre « À propos » conforme au modèle Socle (`swift/AboutWindow.swift`).
@MainActor
enum AboutWindow {
    private static var window: NSWindow?
    private static let sideMargin: CGFloat = 28
    private static let textWidth: CGFloat = 300
    private static let supportURL = URL(string: "https://github.com/sponsors/starbudweiser")!

    private final class SupportOpener: NSObject {
        @MainActor @objc func open() { NSWorkspace.shared.open(AboutWindow.supportURL) }
    }
    private static let supportOpener = SupportOpener()

    static func show() {
        window?.close()
        let w = makeWindow()
        window = w
        w.centerOnAppMainWindow()
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    static func makeWindow() -> NSWindow {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = info["CFBundleVersion"] as? String ?? "1"

        let appImage: NSImage = {
            if let pngURL = Bundle.main.url(forResource: "AppIcon", withExtension: "png"),
               let img = NSImage(contentsOf: pngURL) {
                return img
            }
            if let icnsURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
               let img = NSImage(contentsOf: icnsURL) {
                return img
            }
            return NSApp.applicationIconImage
        }()

        let icon = NSImageView(image: appImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 84).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 84).isActive = true

        let views: [NSView] = [
            icon,
            label("mDOSBOX", size: 17, bold: true),
            label(L("about.version", version, build), secondary: true),
            label(L("about.tagline")),
            label(L("about.authors"), bold: true),
            label(L("about.license")),
            label(L("about.disclaimer"), secondary: true),
            label(L("about.credit"), secondary: true),
            supportLink()
        ]

        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 12
        stack.setCustomSpacing(6, after: views[1])
        stack.setCustomSpacing(18, after: views[2])
        stack.edgeInsets = NSEdgeInsets(top: 28, left: sideMargin, bottom: 28, right: sideMargin)
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.widthAnchor.constraint(equalToConstant: textWidth + 2 * sideMargin).isActive = true

        let w = NSWindow(
            contentRect: .zero,
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        w.title = L("about.menu")
        w.isReleasedWhenClosed = false
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.standardWindowButton(.miniaturizeButton)?.isHidden = true
        w.standardWindowButton(.zoomButton)?.isHidden = true
        w.backgroundColor = Theme.bgNS

        let content = DynamicFillView(Theme.bgNS)
        let bar = DynamicFillView(Theme.panelNS)
        bar.translatesAutoresizingMaskIntoConstraints = false
        let rule = DynamicFillView(Theme.borderNS)
        rule.translatesAutoresizingMaskIntoConstraints = false

        content.addSubview(stack)
        content.addSubview(bar)
        bar.addSubview(rule)

        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: content.topAnchor),
            bar.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            bar.heightAnchor.constraint(equalToConstant: 30),
            rule.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            rule.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
            rule.bottomAnchor.constraint(equalTo: bar.bottomAnchor),
            rule.heightAnchor.constraint(equalToConstant: 0.5),
            stack.topAnchor.constraint(equalTo: bar.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])

        w.contentView = content
        content.layoutSubtreeIfNeeded()
        content.layoutSubtreeIfNeeded()
        w.setContentSize(content.fittingSize)
        return w
    }

    private static func label(_ text: String, size: CGFloat = 12, bold: Bool = false, secondary: Bool = false) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: text)
        let font = bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let color = secondary ? Theme.textMutedNS : (bold ? Theme.textStrongNS : Theme.textNS)
        let attributed = NSAttributedString(string: text, attributes: [
            .font: font,
            .paragraphStyle: paragraph,
            .foregroundColor: color
        ])
        field.attributedStringValue = BrandAttributed.colored(attributed)
        field.alignment = .center
        field.preferredMaxLayoutWidth = textWidth
        field.isSelectable = false
        field.translatesAutoresizingMaskIntoConstraints = false
        field.widthAnchor.constraint(lessThanOrEqualToConstant: textWidth).isActive = true
        return field
    }

    private static func supportLink() -> NSButton {
        let title = NSAttributedString(string: "♥ " + L("about.support"), attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: Theme.textNS,
            .underlineStyle: NSUnderlineStyle.single.rawValue
        ])
        let b = NSButton(title: "", target: supportOpener, action: #selector(SupportOpener.open))
        b.isBordered = false
        b.attributedTitle = title
        return b
    }
}
