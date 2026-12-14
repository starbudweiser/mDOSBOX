import AppKit
import SwiftUI
import UniformTypeIdentifiers
import mDOSBOXCore

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, engine, audio, updates
    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .general: return "settings.tab.general"
        case .engine: return "settings.tab.engine"
        case .audio: return "settings.tab.audio"
        case .updates: return "settings.tab.updates"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .engine: return "cpu"
        case .audio: return "speaker.wave.2"
        case .updates: return "arrow.clockwise"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var store: LibraryStore
    @ObservedObject var engine: EngineManager
    @ObservedObject var updater: Updater
    @ObservedObject var loc = Localization.shared

    @State private var tab: SettingsTab

    init(store: LibraryStore, engine: EngineManager, updater: Updater, initialTab: SettingsTab = .general) {
        self.store = store
        self.engine = engine
        self.updater = updater
        self._tab = State(initialValue: initialTab)
    }

    private var roundness: RoundnessLevel { store.settings.roundness }

    var body: some View {
        VStack(spacing: 0) {
            // Barre d'onglets Flat Round (décalée pour les feux tricolores)
            HStack(spacing: 6) {
                ForEach(SettingsTab.allCases) { item in
                    Button {
                        tab = item
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: item.symbol)
                                .font(.system(size: 17, weight: .medium))
                            Text(L(item.titleKey))
                                .font(.system(size: 11, weight: tab == item ? .semibold : .medium))
                                .lineLimit(1)
                        }
                        .foregroundStyle(tab == item ? Theme.text : Theme.textMuted)
                        .frame(width: 98, height: 52)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(tab == item ? Theme.selected : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 10)
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Theme.border).frame(height: 0.5)
            }

            // Contenu de l'onglet
            VStack(alignment: .leading, spacing: 16) {
                switch tab {
                case .general: generalTab
                case .engine: engineTab
                case .audio: audioTab
                case .updates: updatesTab
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 640)
        .background(Theme.bg)
        .ignoresSafeArea(.container, edges: .top)
    }

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            settingsGroup(L("settings.appearance")) {
                settingsRow(title: L("settings.theme")) {
                    pillSegment(
                        items: [
                            (AppThemeMode.light, L("settings.theme.light")),
                            (AppThemeMode.dark, L("settings.theme.dark")),
                            (AppThemeMode.auto, L("settings.theme.auto"))
                        ],
                        selection: Binding(
                            get: { store.settings.theme },
                            set: { newVal in
                                store.settings.theme = newVal
                                Theme.applyAppearance(newVal)
                                store.saveSettings()
                            }
                        )
                    )
                }

                Divider().overlay(Theme.borderSubtle)

                settingsRow(title: L("settings.radius")) {
                    pillSegment(
                        items: [
                            (RoundnessLevel.soft, L("settings.radius.soft")),
                            (RoundnessLevel.round, L("settings.radius.round")),
                            (RoundnessLevel.extra, L("settings.radius.extra"))
                        ],
                        selection: Binding(
                            get: { store.settings.roundness },
                            set: { newVal in
                                store.settings.roundness = newVal
                                store.saveSettings()
                            }
                        )
                    )
                }

                Divider().overlay(Theme.borderSubtle)

                settingsRow(title: L("settings.language")) {
                    Picker("", selection: Binding(
                        get: { store.settings.languageCode },
                        set: { newVal in
                            store.settings.languageCode = newVal
                            store.saveSettings()
                        }
                    )) {
                        Text(L("settings.language.system")).tag("system")
                        Text("Français").tag("fr")
                        Text("English").tag("en")
                        Text("Español").tag("es")
                        Text("Italiano").tag("it")
                    }
                    .labelsHidden()
                    .frame(width: 170)
                }
            }

            settingsGroup(L("settings.library")) {
                settingsRow(
                    title: L("settings.dosFolder"),
                    subtitle: AppPaths.displayPath(store.settings.defaultDOSFolder),
                    monoSub: true
                ) {
                    Button(L("settings.choose")) {
                        pickDefaultDOSFolder()
                    }
                    .buttonStyle(FlatButtonStyle(.secondary, height: 28, radius: roundness.buttonRadius, horizontalPadding: 12))
                }

                Divider().overlay(Theme.borderSubtle)

                settingsRow(
                    title: L("settings.hideOnLaunch"),
                    subtitle: L("settings.hideOnLaunch.sub")
                ) {
                    Toggle("", isOn: Binding(
                        get: { store.settings.hideOnLaunch },
                        set: { newVal in
                            store.settings.hideOnLaunch = newVal
                            store.saveSettings()
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(Theme.accent)
                }
            }
        }
    }

    private var engineTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            settingsGroup(L("settings.engine.group")) {
                settingsRow(title: L("settings.engine.source")) {
                    pillSegment(
                        items: [
                            (EngineSource.bundled, L("settings.engine.bundled")),
                            (EngineSource.external, L("settings.engine.external"))
                        ],
                        selection: Binding(
                            get: { store.settings.engineSource },
                            set: { newVal in
                                store.settings.engineSource = newVal
                                store.saveSettings()
                                engine.refresh(settings: store.settings)
                            }
                        )
                    )
                }

                Divider().overlay(Theme.borderSubtle)

                settingsRow(
                    title: L("settings.engine.bundledStatus"),
                    subtitle: engine.info.bundledAvailable
                        ? "DOSBox Staging \(engine.info.bundledVersion) · Apple Silicon"
                        : L("settings.engine.absent")
                ) {
                    Text(engine.info.bundledAvailable ? L("settings.engine.verified") : L("settings.engine.absent"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(engine.info.bundledAvailable ? Theme.ok : Theme.warn)
                        .padding(.horizontal, 10)
                        .frame(height: 22)
                        .background(Capsule().fill(Theme.ctl))
                }

                Divider().overlay(Theme.borderSubtle)

                settingsRow(
                    title: L("settings.engine.externalPath"),
                    subtitle: store.settings.externalBinaryPath.isEmpty
                        ? L("settings.engine.externalNone")
                        : AppPaths.displayPath(store.settings.externalBinaryPath),
                    monoSub: true
                ) {
                    Button(L("settings.choose")) {
                        pickExternalBinary()
                    }
                    .buttonStyle(FlatButtonStyle(.secondary, height: 28, radius: roundness.buttonRadius, horizontalPadding: 12))
                }
            }

            settingsGroup(L("settings.engine.defaults")) {
                settingsRow(title: L("settings.engine.defaultShader")) {
                    Picker("", selection: Binding(
                        get: { store.settings.defaultShader },
                        set: { newVal in
                            store.settings.defaultShader = newVal
                            store.saveSettings()
                        }
                    )) {
                        ForEach(GLShader.allCases) { sh in
                            Text(L(sh.localizationKey)).tag(sh)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 210)
                }

                Divider().overlay(Theme.borderSubtle)

                settingsRow(title: L("settings.engine.defaultFullscreen")) {
                    Toggle("", isOn: Binding(
                        get: { store.settings.defaultFullscreen },
                        set: { newVal in
                            store.settings.defaultFullscreen = newVal
                            store.saveSettings()
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(Theme.accent)
                }
            }
        }
    }

    private var audioTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            settingsGroup(L("settings.audio.roms")) {
                settingsRow(
                    title: "MT32_CONTROL.ROM & MT32_PCM.ROM",
                    subtitle: AppPaths.displayPath(AppPaths.mt32RomsDir.path),
                    monoSub: true
                ) {
                    Text(engine.hasMt32Roms
                         ? L("settings.audio.romsFound", engine.mt32RomFiles.count)
                         : L("settings.audio.romsMissing"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(engine.hasMt32Roms ? Theme.ok : Theme.warn)
                        .padding(.horizontal, 10)
                        .frame(height: 22)
                        .background(Capsule().fill(Theme.ctl))
                }

                Divider().overlay(Theme.borderSubtle)

                settingsRow(
                    title: L("settings.audio.romsImport"),
                    subtitle: L("settings.audio.romsImportSub")
                ) {
                    Button(L("settings.audio.import")) {
                        importRoms()
                    }
                    .buttonStyle(FlatButtonStyle(.secondary, height: 28, radius: roundness.buttonRadius, horizontalPadding: 12))
                }
            }

            settingsGroup(L("settings.audio.soundfonts")) {
                settingsRow(title: L("settings.audio.defaultSf2")) {
                    if engine.soundfontFiles.isEmpty {
                        Text(L("settings.audio.noneSf2"))
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.textMuted)
                    } else {
                        Picker("", selection: Binding(
                            get: {
                                engine.selectedSoundfontURL(preferredName: store.settings.defaultSoundfontName)?
                                    .lastPathComponent ?? ""
                            },
                            set: { newVal in
                                store.settings.defaultSoundfontName = newVal
                                store.saveSettings()
                            }
                        )) {
                            ForEach(engine.soundfontFiles, id: \.lastPathComponent) { url in
                                Text(url.lastPathComponent).tag(url.lastPathComponent)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 210)
                    }
                }

                Divider().overlay(Theme.borderSubtle)

                ForEach(AudioLibraryManager.catalog) { pack in
                    let installed = engine.isSoundfontInstalled(pack)
                    let activeName = engine.selectedSoundfontURL(preferredName: store.settings.defaultSoundfontName)?.lastPathComponent
                    let isActive = installed && activeName?.caseInsensitiveCompare(pack.fileName) == .orderedSame
                    let isDownloading = engine.downloadingPackID == pack.id

                    settingsRow(
                        title: "\(pack.title) · \(pack.sizeLabel)",
                        subtitle: L(pack.descKey)
                    ) {
                        if isDownloading {
                            Text("\(Int(engine.downloadProgress * 100)) %")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Theme.accentText)
                                .padding(.horizontal, 10)
                                .frame(height: 26)
                                .background(RoundedRectangle(cornerRadius: roundness.buttonRadius).fill(Theme.ctl))
                        } else if isActive {
                            Text(L("settings.audio.active"))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Theme.onAccent)
                                .padding(.horizontal, 10)
                                .frame(height: 26)
                                .background(RoundedRectangle(cornerRadius: roundness.buttonRadius).fill(Theme.accent))
                        } else if installed {
                            Button(L("settings.audio.use")) {
                                store.settings.defaultSoundfontName = pack.fileName
                                store.saveSettings()
                            }
                            .buttonStyle(FlatButtonStyle(.secondary, height: 26, radius: roundness.buttonRadius, horizontalPadding: 10))
                        } else {
                            Button(L("settings.audio.download")) {
                                engine.downloadSoundfont(pack: pack) { fileName in
                                    store.settings.defaultSoundfontName = fileName
                                    store.saveSettings()
                                }
                            }
                            .disabled(engine.downloadingPackID != nil)
                            .buttonStyle(FlatButtonStyle(.secondary, height: 26, radius: roundness.buttonRadius, horizontalPadding: 10))
                        }
                    }
                    Divider().overlay(Theme.borderSubtle)
                }

                if let dlErr = engine.downloadError {
                    Text(dlErr)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.danger)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                    Divider().overlay(Theme.borderSubtle)
                }

                settingsRow(title: L("settings.audio.addSf2")) {
                    Button(L("settings.audio.importSf2")) {
                        importSoundfont()
                    }
                    .buttonStyle(FlatButtonStyle(.secondary, height: 28, radius: roundness.buttonRadius, horizontalPadding: 12))
                }
            }
        }
    }

    private var updatesTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            settingsGroup(L("upd.group")) {
                settingsRow(
                    title: L("upd.auto"),
                    subtitle: L("upd.autoSub")
                ) {
                    Toggle("", isOn: Binding(
                        get: { store.settings.autoUpdate },
                        set: { newVal in
                            store.settings.autoUpdate = newVal
                            store.saveSettings()
                        }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(Theme.accent)
                }

                Divider().overlay(Theme.borderSubtle)

                settingsRow(
                    title: L("upd.current", updater.currentVersion, updater.currentBuild),
                    subtitle: updateStatusSubtitle
                ) {
                    switch updater.state {
                    case .available(let version):
                        Button(L("upd.install", version)) {
                            Task { await updater.install(busy: engine.isBusy) }
                        }
                        .buttonStyle(FlatButtonStyle(.primary, height: 28, radius: roundness.buttonRadius, horizontalPadding: 14))
                        .disabled(engine.isBusy)
                    case .checking, .downloading:
                        ProgressView()
                            .controlSize(.small)
                    default:
                        Button(L("upd.check")) {
                            Task { await updater.check() }
                        }
                        .buttonStyle(FlatButtonStyle(.primary, height: 28, radius: roundness.buttonRadius, horizontalPadding: 14))
                    }
                }
            }
        }
    }

    private var updateStatusSubtitle: String {
        switch updater.state {
        case .idle: return L("upd.upToDate")
        case .checking: return L("upd.checking")
        case .upToDate: return L("upd.upToDate")
        case .available(let v): return L("upd.available", v)
        case .downloading: return L("upd.downloading")
        case .failed(let msg): return msg
        }
    }

    private func settingsGroup<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textMuted)
                .padding(.leading, 8)
            VStack(spacing: 0) {
                content()
            }
            .flatSurface(fill: Theme.card, radius: 13)
        }
    }

    private func settingsRow<Trailing: View>(
        title: String,
        subtitle: String? = nil,
        monoSub: Bool = false,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(monoSub ? .system(size: 11.5, design: .monospaced) : .system(size: 11.5))
                        .foregroundStyle(monoSub ? Theme.accentText : Theme.textMuted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 44)
    }

    private func pillSegment<T: Hashable>(items: [(T, String)], selection: Binding<T>) -> some View {
        HStack(spacing: 2) {
            ForEach(items, id: \.0) { value, label in
                Button {
                    selection.wrappedValue = value
                } label: {
                    Text(label)
                        .font(.system(size: 12, weight: selection.wrappedValue == value ? .semibold : .regular))
                        .foregroundStyle(selection.wrappedValue == value ? Theme.onAccent : Theme.textMuted)
                        .padding(.horizontal, 12)
                        .frame(height: 24)
                        .background(
                            Capsule().fill(selection.wrappedValue == value ? Theme.accent : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(Theme.ctl))
    }

    private func pickDefaultDOSFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        if panel.runModal() == .OK, let url = panel.url {
            store.settings.defaultDOSFolder = url.path
            store.saveSettings()
        }
    }

    private func pickExternalBinary() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        if panel.runModal() == .OK, let url = panel.url {
            store.settings.externalBinaryPath = url.path
            store.saveSettings()
            engine.refresh(settings: store.settings)
        }
    }

    private func importRoms() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        let romType = UTType(filenameExtension: "rom") ?? .data
        panel.allowedContentTypes = [romType]
        if panel.runModal() == .OK {
            try? engine.importMt32Roms(from: panel.urls)
        }
    }

    private func importSoundfont() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        let sf2Type = UTType(filenameExtension: "sf2") ?? .data
        panel.allowedContentTypes = [sf2Type]
        if panel.runModal() == .OK, let url = panel.url,
           let name = try? engine.importSoundfont(from: url) {
            store.settings.defaultSoundfontName = name
            store.saveSettings()
        }
    }
}
