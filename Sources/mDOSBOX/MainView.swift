import AppKit
import SwiftUI
import UniformTypeIdentifiers
import mDOSBOXCore

enum WorkspaceMode: Equatable {
    case library
    case confEditor
    case mediaSaves
}

struct MainView: View {
    @ObservedObject var store: LibraryStore
    @ObservedObject var engine: EngineManager
    @ObservedObject var loc = Localization.shared

    let onOpenSettings: (SettingsTab) -> Void

    @State private var mode: WorkspaceMode = .library
    @State private var showAddSheet: Bool = false
    @State private var pendingImportURL: URL?
    @State private var autoConfigBanner: String?
    @State private var isScanning: Bool = false
    @State private var scanStatusText: String?
    @State private var mediaCounts: (images: Int, videos: Int) = (0, 0)
    @State private var showSplash: Bool = true
    @FocusState private var searchFocused: Bool

    private var roundness: RoundnessLevel { store.settings.roundness }
    private var selectedGame: GameProfile? { store.selectedGame }

    var body: some View {
        VStack(spacing: 0) {
            titlebar
            workspaceBody
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
                .blur(radius: showSplash ? 3 : 0)
                .overlay(Theme.bg.opacity(showSplash ? 0.2 : 0).allowsHitTesting(false))
                .animation(.easeOut(duration: 0.2), value: showSplash)
        }
        .background(Theme.bg)
        .ignoresSafeArea(.container, edges: .top)
        .overlay {
            if showSplash {
                SplashView { withAnimation(.easeOut(duration: 0.2)) { showSplash = false } }
            }
        }
        .sheet(isPresented: $showAddSheet, onDismiss: { pendingImportURL = nil }) {
            AddGameSheet(store: store, engine: engine, initialFolderURL: pendingImportURL)
                .flatRoundSheet()
        }
        .onAppear {
            engine.refresh(settings: store.settings)
            refreshMediaCounts()
        }
        .onChange(of: store.selectedGameID) { _, _ in
            autoConfigBanner = nil
            refreshMediaCounts()
        }
        .onReceive(NotificationCenter.default.publisher(for: .mdosboxAddGame)) { _ in
            pendingImportURL = nil
            showAddSheet = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .mdosboxLaunchPrompt)) { _ in
            launchPrompt()
        }
        .onReceive(NotificationCenter.default.publisher(for: .mdosboxLaunchSelected)) { _ in
            if let g = selectedGame { launchGame(g) }
        }
    }

    // MARK: - Barre de titre compacte 36 px
    private var titlebar: some View {
        HStack(spacing: 12) {
            // Marge gauche pour les 3 feux tricolores de la fenêtre macOS
            Spacer().frame(width: 68)

            BrandNameText(size: 14, weight: .bold)

            HStack(spacing: 7) {
                Circle()
                    .fill(engineStatusDotColor)
                    .frame(width: 7, height: 7)
                Text(engineStatusText)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textMuted)
                    .lineLimit(1)
            }
            .padding(.leading, 4)

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                if mode != .library {
                    Button(L("titlebar.back")) {
                        mode = .library
                    }
                    .buttonStyle(FlatButtonStyle(.secondary, height: 26, radius: roundness.buttonRadius))
                } else {
                    Button {
                        launchPrompt()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "terminal")
                                .font(.system(size: 11.5, weight: .medium))
                            Text(L("titlebar.prompt"))
                        }
                    }
                    .buttonStyle(FlatButtonStyle(.secondary, height: 26, radius: roundness.buttonRadius))

                    Button {
                        pickAndScanFolder()
                    } label: {
                        HStack(spacing: 5) {
                            if isScanning {
                                ProgressView()
                                    .controlSize(.mini)
                            } else {
                                Image(systemName: "folder.badge.magnifyingglass")
                                    .font(.system(size: 11.5, weight: .semibold))
                            }
                            Text(isScanning ? L("scan.progress") : L("scan.folder"))
                        }
                    }
                    .disabled(isScanning)
                    .buttonStyle(FlatButtonStyle(.secondary, height: 26, radius: roundness.buttonRadius))

                    Button {
                        pendingImportURL = nil
                        showAddSheet = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "plus")
                                .font(.system(size: 11.5, weight: .semibold))
                            Text(L("titlebar.add"))
                        }
                    }
                    .buttonStyle(FlatButtonStyle(.secondary, height: 26, radius: roundness.buttonRadius))

                    Button {
                        onOpenSettings(.general)
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 12.5, weight: .medium))
                    }
                    .buttonStyle(FlatButtonStyle(.secondary, height: 26, radius: roundness.buttonRadius, fixedWidth: 28))
                    .help(L("titlebar.settings"))
                }
            }
        }
        .padding(.trailing, 16)
        .frame(height: 38)
        .background(Theme.bg)
    }

    private var engineStatusDotColor: Color {
        if engine.isBusy { return Theme.accent }
        return engine.info.available ? Theme.ok : Theme.warn
    }

    private var engineStatusText: String {
        if mode == .confEditor, let g = selectedGame {
            return L("conf.header", g.title, AppPaths.confFile(for: g.id).lastPathComponent)
        }
        if mode == .mediaSaves, let g = selectedGame {
            return L("media.header", g.title)
        }
        if let rid = engine.runningGameID, let running = store.games.first(where: { $0.id == rid }) {
            return L("titlebar.engine.running", running.title)
        }
        if !engine.info.available {
            return L("titlebar.engine.missing")
        }
        switch engine.info.source {
        case .bundled:
            return L("titlebar.engine.bundled", engine.info.version)
        case .external:
            return L("titlebar.engine.external", engine.info.version)
        }
    }

    // MARK: - Corps de la fenêtre
    @ViewBuilder
    private var workspaceBody: some View {
        switch mode {
        case .confEditor:
            if let g = selectedGame {
                ConfEditorView(store: store, engine: engine, game: g) { mode = .library }
            }
        case .mediaSaves:
            if let g = selectedGame {
                MediaSavesView(store: store, game: g) { mode = .library }
            }
        case .library:
            HStack(spacing: 8) {
                sidebar
                    .frame(width: 288)
                mainPane
            }
        }
    }

    // MARK: - Colonne latérale (288 px)
    private var sidebar: some View {
        VStack(spacing: 10) {
            // Logo mDOSBOX
            if let logo = Logos.image("mdosbox-logo") {
                VStack(spacing: 8) {
                    Image(nsImage: logo)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(height: 84)
                        .frame(maxWidth: .infinity)
                    Rectangle()
                        .fill(Theme.border)
                        .frame(height: 0.5)
                }
                .padding(.top, 2)
            }
            if store.games.isEmpty {
                VStack(spacing: 6) {
                    Text(L("side.empty.title"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text(L("side.empty.desc"))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textMuted)
                        .multilineTextAlignment(.center)
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(
                    RoundedRectangle(cornerRadius: roundness.cardRadius, style: .continuous)
                        .strokeBorder(Theme.border, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                )
            } else {
                // Filtre calculé une seule fois par rendu.
                let shown = store.filteredGames
                // Champ de recherche en pilule
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.textMuted)
                    TextField(L("side.search"), text: $store.searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.text)
                        .focused($searchFocused)
                    if !store.searchQuery.isEmpty {
                        Button { store.searchQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textMuted)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L("a11y.clear"))
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(Capsule().fill(Theme.field))
                .background {
                    // ⌘F place le curseur dans la recherche.
                    Button("") { searchFocused = true }
                        .keyboardShortcut("f", modifiers: .command)
                        .opacity(0)
                        .accessibilityHidden(true)
                }

                // Grille symétrique 2x2 pour les filtres (aucune ligne orpheline)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    filterPill(.all, label: L("side.filter.all"))
                    filterPill(.favorites, label: L("side.filter.fav"))
                    filterPill(.recent, label: L("side.filter.recent"))
                    filterPill(.mt32, label: L("side.filter.mt32"))
                }

                // En-tête Bibliothèque + compteur
                HStack {
                    Text(L("side.library").uppercased())
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(0.5)
                    Spacer()
                    let c = shown.count
                    Text(c == 1 ? L("side.count.one", c) : L("side.count.other", c))
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                }
                .foregroundStyle(Theme.textMuted)
                .padding(.horizontal, 4)
                .padding(.top, 2)

                // Liste des jeux (titre sur 1 seule ligne, sélection sans contour coloré)
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(shown) { game in
                            gameRow(game)
                        }
                    }
                }
            }

            // Encart de résumé centré en bas de barre latérale (règle Socle)
            VStack(spacing: 4) {
                Text(engine.info.available ? L("side.summary.ready") : L("side.summary.missing"))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text(summarySubtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textMuted)
                    .lineLimit(1)
                Button(store.games.isEmpty ? L("side.summary.configRoms") : L("side.summary.openFolder")) {
                    if store.games.isEmpty {
                        onOpenSettings(.audio)
                    } else {
                        let url = URL(fileURLWithPath: AppPaths.expandTilde(store.settings.defaultDOSFolder), isDirectory: true)
                        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(FlatButtonStyle(.secondary, height: 26, radius: roundness.buttonRadius))
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .flatSurface(fill: Theme.cardAlt, radius: roundness.cardRadius)
        }
        .padding(12)
        .frame(maxHeight: .infinity)
        .flatSurface(fill: Theme.panel, radius: roundness.cardRadius, borderColor: Theme.border)
    }

    private var summarySubtitle: String {
        let sf2Name = engine.selectedSoundfontURL(preferredName: store.settings.defaultSoundfontName)?
            .deletingPathExtension().lastPathComponent
        if engine.hasMt32Roms, let sf2 = sf2Name {
            return L("side.summary.roms.ready", sf2)
        }
        if let sf2 = sf2Name {
            return L("side.summary.roms.partial", sf2)
        }
        return L("side.summary.roms.none", engine.info.version.isEmpty ? "0.82" : engine.info.version)
    }

    private func filterPill(_ f: LibraryFilter, label: String) -> some View {
        let isOn = store.filter == f
        return Button {
            store.filter = f
        } label: {
            HStack {
                Text(label)
                    .font(.system(size: 12, weight: isOn ? .semibold : .medium))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text("\(store.count(for: f))")
                    .font(.system(size: 11).monospacedDigit())
                    .opacity(isOn ? 0.85 : 0.72)
            }
            .foregroundStyle(isOn ? Theme.onAccent : Theme.text)
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background(Capsule().fill(isOn ? Theme.accent : Theme.ctl))
        }
        .buttonStyle(.plain)
    }

    private func gameRow(_ game: GameProfile) -> some View {
        let isSelected = selectedGame?.id == game.id
        let pair = Theme.pastelPair(game.color)
        return Button {
            store.selectedGameID = game.id
        } label: {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(pair.bg)
                    .frame(width: 32, height: 32)
                    .overlay(
                        Text(game.monogram)
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(pair.fg)
                    )

                VStack(alignment: .leading, spacing: 1) {
                    Text(game.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .layoutPriority(1)
                    Text("\(String(game.year)) · \(genreLabel(game.genre))")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textMuted)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(game.audioBadge)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Theme.accentText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Theme.ctl))
                    .fixedSize()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: roundness.rowRadius, style: .continuous)
                    .fill(isSelected ? Theme.selected : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(game.title)
    }

    // MARK: - Zone principale (Fiche jeu ou Premier lancement)
    @ViewBuilder
    private var mainPane: some View {
        if let game = selectedGame {
            gameDetailPane(game)
        } else {
            welcomePane
        }
    }

    private func gameDetailPane(_ game: GameProfile) -> some View {
        let pair = Theme.pastelPair(game.color)
        let isRunningThis = engine.runningGameID == game.id

        return VStack(spacing: 12) {
            // En-tête du jeu (Hero)
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(pair.bg)
                    .frame(width: 54, height: 54)
                    .overlay(
                        Text(game.monogram)
                            .font(.system(size: 18, weight: .heavy))
                            .foregroundStyle(pair.fg)
                    )

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(game.title)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        Text("\(genreLabel(game.genre)) · \(String(game.year))")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.textMuted)
                            .padding(.horizontal, 9)
                            .frame(height: 21)
                            .background(Capsule().fill(Theme.ctl))
                        if game.playtimeSeconds > 0 {
                            Text(formatPlaytime(game.playtimeSeconds))
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(Theme.ok)
                                .padding(.horizontal, 9)
                                .frame(height: 21)
                                .background(Capsule().fill(Theme.ctl))
                        }
                    }

                    HStack(spacing: 7) {
                        if !game.studio.isEmpty {
                            Text(game.studio)
                                .foregroundStyle(Theme.textMuted)
                            Text("·").foregroundStyle(Theme.textMuted)
                        }
                        Text(AppPaths.displayPath(game.folderPath))
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(Theme.accentText)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text("·").foregroundStyle(Theme.textMuted)
                        Text(lastPlayedText(game.lastPlayedAt))
                            .foregroundStyle(Theme.textMuted)
                            .lineLimit(1)
                    }
                    .font(.system(size: 12))
                }

                Spacer(minLength: 8)

                // Actions principales : Lancer · Config Auto · Éditer .conf · …
                HStack(spacing: 8) {
                    Button {
                        if isRunningThis {
                            engine.stopActiveProcess()
                        } else {
                            launchGame(game)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isRunningThis ? "stop.fill" : "play.fill")
                                .font(.system(size: 11))
                            Text(isRunningThis ? L("hero.stop") : L("hero.launch"))
                        }
                    }
                    .buttonStyle(FlatButtonStyle(.primary, height: 34, radius: roundness.buttonRadius, horizontalPadding: 16))

                    Button {
                        runAutoConfigForSelected(game)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "wand.and.stars")
                                .font(.system(size: 12))
                            Text(L("hero.autoConfig"))
                        }
                    }
                    .buttonStyle(FlatButtonStyle(.secondary, height: 34, radius: roundness.buttonRadius, horizontalPadding: 13))

                    Button(L("hero.editConf")) {
                        mode = .confEditor
                    }
                    .buttonStyle(FlatButtonStyle(.secondary, height: 34, radius: roundness.buttonRadius, horizontalPadding: 13))

                    Menu {
                        Button(game.isFavorite ? L("hero.action.unfavorite") : L("hero.action.favorite")) {
                            store.toggleFavorite(id: game.id)
                        }
                        Button(L("hero.action.reveal")) {
                            NSWorkspace.shared.open(URL(fileURLWithPath: AppPaths.expandTilde(game.folderPath)))
                        }
                        Button(L("hero.action.duplicate")) {
                            store.duplicateGame(id: game.id)
                        }
                        Divider()
                        Button(L("hero.action.delete"), role: .destructive) {
                            store.removeGame(id: game.id)
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.text)
                            .frame(width: 34, height: 34)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .frame(width: 34, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: roundness.buttonRadius, style: .continuous)
                            .fill(Theme.ctl)
                    )
                    .help(L("hero.more"))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .flatSurface(fill: Theme.card, radius: roundness.cardRadius)

            // Retour discret d'erreur ou de Config Auto
            if isScanning {
                HStack(spacing: 8) {
                    if let logo = Logos.image("mdosbox-logo") {
                        Image(nsImage: logo)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fit)
                            .frame(height: 34)
                            .accessibilityHidden(true)
                    }
                    ProgressView()
                        .controlSize(.small)
                    Text(scanStatusText ?? L("scan.progress"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.text)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .flatSurface(fill: Theme.card, radius: roundness.buttonRadius)
            } else if let err = engine.lastError {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Theme.danger)
                    Text(err)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.text)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .flatSurface(fill: Theme.card, radius: roundness.buttonRadius)
            } else if let banner = autoConfigBanner {
                HStack(spacing: 8) {
                    Image(systemName: "wand.and.stars")
                        .foregroundStyle(Theme.ok)
                    Text(banner)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.text)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .flatSurface(fill: Theme.card, radius: roundness.buttonRadius)
            }

            // Grille 2x2 de 4 cartes matérielles DOSBox Staging (hauteurs égales, zéro vide)
            Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    videoCard(game)
                    audioCard(game)
                }
                GridRow {
                    cpuCard(game)
                    driveCard(game)
                }
            }
            .frame(maxHeight: .infinity)

            // Pied de fiche (Manette + Captures + Docteur DOS)
            let doctor = DOSDoctor.diagnoseAndPrepare(
                gameFolder: URL(fileURLWithPath: AppPaths.expandTilde(game.folderPath), isDirectory: true),
                executable: game.executable,
                midiAvailable: game.midiSynth != .none,
                profilesDir: AppPaths.profilesDir,
                gameID: game.id,
                dryRun: true
            )
            HStack(spacing: 12) {
                HStack(spacing: 14) {
                    HStack(spacing: 6) {
                        Circle().fill(Theme.ok).frame(width: 7, height: 7)
                        if doctor.hasFixes {
                            Text(L("doctor.title") + " :")
                                .foregroundStyle(Theme.textMuted)
                            Text(doctor.summary)
                                .fontWeight(.semibold)
                                .foregroundStyle(Theme.accentText)
                                .lineLimit(1)
                        } else {
                            Text(L("foot.controller"))
                                .foregroundStyle(Theme.textMuted)
                            Text(L("foot.controller.ready"))
                                .fontWeight(.semibold)
                                .foregroundStyle(Theme.text)
                        }
                    }
                    HStack(spacing: 6) {
                        Text(L("foot.captures"))
                            .foregroundStyle(Theme.textMuted)
                        Text(L("foot.captures.summary", mediaCounts.images, mediaCounts.videos))
                            .fontWeight(.semibold)
                            .monospacedDigit()
                            .foregroundStyle(Theme.text)
                    }
                }
                .font(.system(size: 12))

                Spacer()

                HStack(spacing: 6) {
                    Button(L("foot.mapper")) {
                        engine.launch(game: game, settings: store.settings, extraArgs: ["-startmapper"])
                    }
                    .buttonStyle(FlatButtonStyle(.secondary, height: 26, radius: roundness.buttonRadius))

                    Button(L("foot.mediaSaves")) {
                        mode = .mediaSaves
                    }
                    .buttonStyle(FlatButtonStyle(.secondary, height: 26, radius: roundness.buttonRadius))

                    Button(L("foot.log")) {
                        mode = .confEditor
                    }
                    .buttonStyle(FlatButtonStyle(.secondary, height: 26, radius: roundness.buttonRadius))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .flatSurface(fill: Theme.card, radius: roundness.cardRadius)
        }
        .padding(.horizontal, 18)
        .padding(.top, 16)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .flatSurface(fill: Theme.mainBg, radius: roundness.cardRadius, borderColor: Theme.border)
    }

    // MARK: - 4 Cartes matérielles DOSBox Staging
    private func videoCard(_ game: GameProfile) -> some View {
        configCard(title: L("card.video.title"), subtitle: L("card.video.sub"), icon: "display", color: .cyan) {
            kvRow(L("card.video.shader")) {
                menuPicker(selection: Binding(
                    get: { game.shader },
                    set: { v in mutate(game) { $0.shader = v } }
                ), label: L(game.shader.localizationKey)) {
                    ForEach(GLShader.allCases) { s in Text(L(s.localizationKey)).tag(s) }
                }
            }
            kvRow(L("card.video.aspect")) {
                menuPicker(selection: Binding(
                    get: { game.aspect },
                    set: { v in mutate(game) { $0.aspect = v } }
                ), label: L(game.aspect.localizationKey)) {
                    ForEach(AspectMode.allCases) { a in Text(L(a.localizationKey)).tag(a) }
                }
            }
            kvRow(L("card.video.display")) {
                Button(game.fullscreen ? L("card.video.fullscreen") : L("card.video.windowed")) {
                    mutate(game) { $0.fullscreen.toggle() }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.text)
            }
            kvRow(L("card.video.sync")) {
                Button(game.vsync ? L("card.video.vsync.on") : L("card.video.vsync.off")) {
                    mutate(game) { $0.vsync.toggle() }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.text)
            }
        }
    }

    private func audioCard(_ game: GameProfile) -> some View {
        configCard(title: L("card.audio.title"), subtitle: L("card.audio.sub"), icon: "speaker.wave.2", color: .lav) {
            kvRow(L("card.audio.soundcard")) {
                menuPicker(selection: Binding(
                    get: { game.soundCard },
                    set: { v in mutate(game) { $0.soundCard = v } }
                ), label: L(game.soundCard.localizationKey)) {
                    ForEach(SoundCard.allCases) { c in Text(L(c.localizationKey)).tag(c) }
                }
            }
            kvRow(L("card.audio.midi")) {
                menuPicker(selection: Binding(
                    get: { game.midiSynth },
                    set: { v in mutate(game) { $0.midiSynth = v } }
                ), label: L(game.midiSynth.localizationKey)) {
                    ForEach(MidiSynth.allCases) { m in Text(L(m.localizationKey)).tag(m) }
                }
            }
            kvRow(L("card.audio.fx")) {
                menuPicker(selection: Binding(
                    get: { game.audioFx },
                    set: { v in mutate(game) { $0.audioFx = v } }
                ), label: L(game.audioFx.localizationKey)) {
                    ForEach(AudioFX.allCases) { fx in Text(L(fx.localizationKey)).tag(fx) }
                }
            }
            kvRow(L("card.audio.volume")) {
                HStack(spacing: 8) {
                    Slider(
                        value: Binding(
                            get: { Double(game.volume) },
                            set: { v in mutate(game) { $0.volume = Int(v.rounded()) } }
                        ),
                        in: 0...100,
                        step: 5
                    )
                    .tint(Theme.accent)
                    .frame(width: 96)
                    Text("\(game.volume) %")
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Theme.text)
                        .frame(width: 38, alignment: .trailing)
                }
            }
        }
    }

    private func cpuCard(_ game: GameProfile) -> some View {
        configCard(title: L("card.cpu.title"), subtitle: L("card.cpu.sub"), icon: "cpu", color: .peach) {
            kvRow(L("card.cpu.core")) {
                menuPicker(selection: Binding(
                    get: { game.cpuCore },
                    set: { v in mutate(game) { $0.cpuCore = v } }
                ), label: L(game.cpuCore.localizationKey)) {
                    ForEach(CPUCore.allCases) { c in Text(L(c.localizationKey)).tag(c) }
                }
            }
            kvRow(L("card.cpu.arch")) {
                menuPicker(selection: Binding(
                    get: { game.cpuArch },
                    set: { v in mutate(game) { $0.cpuArch = v } }
                ), label: L(game.cpuArch.localizationKey)) {
                    ForEach(CPUArch.allCases) { a in Text(L(a.localizationKey)).tag(a) }
                }
            }
            kvRow(L("card.cpu.cycles")) {
                menuPicker(selection: Binding(
                    get: { game.cpuCycles },
                    set: { v in mutate(game) { $0.cpuCycles = v } }
                ), label: game.cyclesDisplay) {
                    Text("Auto (max 100 %)").tag("max")
                    Text("3 000 cycles (286)").tag("3000")
                    Text("6 000 cycles (386)").tag("6000")
                    Text("12 000 cycles (486)").tag("12000")
                    Text("20 000 cycles (486 DX2)").tag("20000")
                    Text("30 000 cycles (Pentium)").tag("30000")
                }
            }
            kvRow(L("card.cpu.ram")) {
                menuPicker(selection: Binding(
                    get: { game.ramMB },
                    set: { v in mutate(game) { $0.ramMB = v } }
                ), label: game.ramDisplay) {
                    Text("4 \(L("unit.mb"))").tag(4)
                    Text("8 \(L("unit.mb"))").tag(8)
                    Text("16 \(L("unit.mb"))").tag(16)
                    Text("32 \(L("unit.mb"))").tag(32)
                    Text("64 \(L("unit.mb"))").tag(64)
                }
            }
        }
    }

    private func driveCard(_ game: GameProfile) -> some View {
        configCard(title: L("card.drive.title"), subtitle: L("card.drive.sub"), icon: "externaldrive", color: .mint) {
            kvRow(L("card.drive.c")) {
                Text(AppPaths.displayPath(game.folderPath))
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(Theme.accentText)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            kvRow(L("card.drive.d")) {
                Button {
                    pickCDImageFor(game)
                } label: {
                    Text(game.cdImagePath.map { URL(fileURLWithPath: $0).lastPathComponent } ?? L("card.drive.none"))
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(Theme.accentText)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .buttonStyle(.plain)
            }
            kvRow(L("card.drive.exe")) {
                ExecutablePicker(game: game) { exe in
                    var updated = game
                    updated.executable = exe
                    store.updateGame(updated)
                }
            }
            kvRow(L("card.drive.args")) {
                Text(game.arguments.isEmpty ? L("card.drive.argsNone") : game.arguments)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(Theme.accentText)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
    }

    private func configCard<Content: View>(
        title: String,
        subtitle: String,
        icon: String,
        color: PastelColor,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let pair = Theme.pastelPair(color)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(pair.bg)
                    .frame(width: 28, height: 28)
                    .overlay(
                        Image(systemName: icon)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(pair.fg)
                    )
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.textMuted)
                }
            }

            VStack(spacing: 7) {
                content()
            }
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .flatSurface(fill: Theme.card, radius: roundness.cardRadius)
    }

    private func kvRow<Content: View>(_ label: String, @ViewBuilder value: () -> Content) -> some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textMuted)
                .lineLimit(1)
            Spacer(minLength: 6)
            value()
        }
        .frame(minHeight: 26)
    }

    private func menuPicker<T: Hashable, Content: View>(
        selection: Binding<T>,
        label: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        Menu {
            Picker("", selection: selection) {
                content()
            }
            .labelsHidden()
        } label: {
            (Text(label).foregroundColor(Theme.text) + Text("  ▾").foregroundColor(Theme.textMuted))
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(height: 26)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .background(
            RoundedRectangle(cornerRadius: roundness.buttonRadius, style: .continuous)
                .fill(Theme.ctl)
        )
    }

    // MARK: - Écran 2 : Premier lancement (État vide)
    private var welcomePane: some View {
        VStack(spacing: 16) {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(nsColor: NSColor(srgbRed: 0.96, green: 0.62, blue: 0.04, alpha: 1)))
                .frame(width: 80, height: 80)
                .overlay(
                    Image(systemName: "terminal")
                        .font(.system(size: 36, weight: .bold))
                        .foregroundStyle(Color.white)
                )

            BrandNameText(size: 24, weight: .bold)

            Text(L("welcome.desc"))
                .font(.system(size: 13.5))
                .foregroundStyle(Theme.textMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)

            HStack(spacing: 10) {
                Button(L("welcome.addFirst")) {
                    pendingImportURL = nil
                    showAddSheet = true
                }
                .buttonStyle(FlatButtonStyle(.primary, height: 34, radius: roundness.buttonRadius, horizontalPadding: 16))

                Button(L("scan.folder")) {
                    pickAndScanFolder()
                }
                .buttonStyle(FlatButtonStyle(.secondary, height: 34, radius: roundness.buttonRadius, horizontalPadding: 14))

                Button(L("welcome.openPrompt")) {
                    launchPrompt()
                }
                .buttonStyle(FlatButtonStyle(.secondary, height: 34, radius: roundness.buttonRadius, horizontalPadding: 16))
            }
            .padding(.top, 2)

            Text(L("welcome.quickImport").uppercased())
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(Theme.textMuted)
                .padding(.top, 10)

            HStack(spacing: 10) {
                importTile(icon: "folder", color: .cyan, title: L("welcome.tile.folder.title"), sub: L("welcome.tile.folder.sub")) {
                    quickImport(allowDirs: true, allowFiles: false, types: [.folder])
                }
                importTile(icon: "archivebox", color: .peach, title: L("welcome.tile.zip.title"), sub: L("welcome.tile.zip.sub")) {
                    quickImport(allowDirs: false, allowFiles: true, types: [.zip])
                }
                importTile(icon: "opticaldisc", color: .lav, title: L("welcome.tile.iso.title"), sub: L("welcome.tile.iso.sub")) {
                    pendingImportURL = nil
                    showAddSheet = true
                }
                importTile(icon: "play.fill", color: .mint, title: L("welcome.tile.gog.title"), sub: L("welcome.tile.gog.sub")) {
                    quickImport(allowDirs: true, allowFiles: false, types: [.folder])
                }
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .flatSurface(fill: Theme.mainBg, radius: roundness.cardRadius, borderColor: Theme.border)
    }

    private func importTile(icon: String, color: PastelColor, title: String, sub: String, action: @escaping () -> Void) -> some View {
        let pair = Theme.pastelPair(color)
        return Button(action: action) {
            VStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(pair.bg)
                    .frame(width: 38, height: 38)
                    .overlay(
                        Image(systemName: icon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(pair.fg)
                    )
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text(sub)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textMuted)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 14)
            .frame(width: 156)
            .flatSurface(fill: Theme.card, radius: 14)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Actions
    private func mutate(_ game: GameProfile, _ edit: (inout GameProfile) -> Void) {
        var updated = game
        edit(&updated)
        updated.customConfOverride = false
        store.updateGame(updated)
        _ = engine.syncConfFile(for: updated, settings: store.settings)
    }

    private func runAutoConfigForSelected(_ game: GameProfile) {
        guard let match = store.applyAutoConfig(for: game.id, hasMt32Roms: engine.hasMt32Roms) else { return }
        if let updated = store.games.first(where: { $0.id == game.id }) {
            _ = engine.syncConfFile(for: updated, settings: store.settings)
        }
        switch match {
        case .exact(let entry, let mt32Fallback):
            var msg = L("autoconf.matched", entry.title, "\(entry.year)")
            if mt32Fallback { msg += " · " + L("autoconf.mt32Fallback") }
            autoConfigBanner = msg
        case .engineFamily(let name, _, let mt32Fallback):
            var msg = L("autoconf.engineFallback", name)
            if mt32Fallback { msg += " · " + L("autoconf.mt32Fallback") }
            autoConfigBanner = msg
        case .genericBalanced:
            autoConfigBanner = L("autoconf.notFound")
        }
    }

    private func launchGame(_ game: GameProfile) {
        let shouldHide = store.settings.hideOnLaunch
        engine.launch(game: game, settings: store.settings) { seconds in
            store.recordSession(gameID: game.id, durationSeconds: seconds)
            if seconds >= 30 {
                Task.detached(priority: .utility) {
                    MediaAndSavesManager.createAutoSnapshot(for: game)
                }
            }
            refreshMediaCounts()
            if shouldHide && !engine.isBusy {
                NSApp.unhide(nil)
                NSApp.activate(ignoringOtherApps: true)
            }
        }
        if shouldHide && engine.isBusy {
            NSApp.hide(nil)
        }
    }

    private func pickAndScanFolder() {
        guard !isScanning else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = L("scan.folder")
        if panel.runModal() == .OK, let url = panel.url {
            isScanning = true
            scanStatusText = L("scan.progress")
            autoConfigBanner = nil
            let hasMt32 = engine.hasMt32Roms
            Task {
                let removed = store.removeMissingGames(under: url)
                let added = await store.scanAndAutoConfigureFolderAsync(at: url, hasMt32Roms: hasMt32) { itemName in
                    scanStatusText = L("scan.progress.item", itemName)
                }
                isScanning = false
                scanStatusText = nil
                var parts: [String] = []
                if added > 0 { parts.append(L("scan.result", added)) }
                if removed > 0 { parts.append(L("scan.removed", removed)) }
                autoConfigBanner = parts.isEmpty ? L("scan.none") : parts.joined(separator: " · ")
            }
        }
    }

    private func launchPrompt() {
        engine.launchPrompt(settings: store.settings)
    }

    private func pickCDImageFor(_ game: GameProfile) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        let iso = UTType(filenameExtension: "iso") ?? .data
        let cue = UTType(filenameExtension: "cue") ?? .data
        panel.allowedContentTypes = [iso, cue]
        if panel.runModal() == .OK, let url = panel.url {
            mutate(game) { $0.cdImagePath = url.path }
        }
    }

    private func quickImport(allowDirs: Bool, allowFiles: Bool, types: [UTType]) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = allowDirs
        panel.canChooseFiles = allowFiles
        panel.allowedContentTypes = types
        if panel.runModal() == .OK, let url = panel.url {
            pendingImportURL = url
            showAddSheet = true
        }
    }

    private func refreshMediaCounts() {
        guard let g = selectedGame else { mediaCounts = (0, 0); return }
        mediaCounts = MediaAndSavesManager.mediaCounts(for: g.id)
    }

    private func formatPlaytime(_ seconds: Int) -> String {
        let mins = seconds / 60
        let h = mins / 60
        let m = mins % 60
        if h > 0 { return L("hero.playtime.hm", h, m) }
        return L("hero.playtime.m", max(1, m))
    }

    private func lastPlayedText(_ date: Date?) -> String {
        guard let date else { return L("hero.neverPlayed") }
        let rel = RelativeDateTimeFormatter()
        rel.locale = Locale(identifier: Localization.shared.currentLanguage)
        rel.unitsStyle = .short
        return L("hero.lastPlayed", rel.localizedString(for: date, relativeTo: Date()))
    }
}

extension Notification.Name {
    static let mdosboxAddGame = Notification.Name("mdosbox.addGame")
    static let mdosboxLaunchPrompt = Notification.Name("mdosbox.launchPrompt")
    static let mdosboxLaunchSelected = Notification.Name("mdosbox.launchSelected")
}

/// Choix du programme lancé, parmi ceux trouvés dans le dossier du jeu.
private struct ExecutablePicker: View {
    let game: GameProfile
    let onPick: (String) -> Void
    @State private var choices: [String] = []

    var body: some View {
        Menu {
            ForEach(choices, id: \.self) { exe in
                Button(exe) { onPick(exe) }
            }
        } label: {
            Text(game.executable.isEmpty ? "C:\\>" : game.executable)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(Theme.accentText)
                .lineLimit(1)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(choices.isEmpty)
        .task(id: game.folderPath) { choices = LibraryStore.scanExecutables(in: game.folderPath) }
    }
}
