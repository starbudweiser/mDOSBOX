import AppKit
import SwiftUI
import UniformTypeIdentifiers
import mDOSBOXCore

struct AddGameSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var store: LibraryStore
    @ObservedObject var engine: EngineManager

    var initialFolderURL: URL?

    @State private var folderPath: String = ""
    @State private var detectedExecutables: [String] = []
    @State private var title: String = ""
    @State private var studio: String = ""
    @State private var genre: String = "DOS"
    @State private var yearText: String = "1994"
    @State private var selectedExecutable: String = ""
    @State private var preset: HardwarePreset = .auto
    @State private var cdImagePath: String = ""
    @State private var color: PastelColor = .cyan
    @State private var presetChosen = false
    /// Archive .ZIP extraite à part tant que l'ajout n'est pas validé.
    @State private var stagedArchive: URL?
    @State private var stagingDir: URL?
    @State private var autoConfigNote: String?
    @State private var pendingProfile: GameProfile?
    @State private var errorMessage: String?

    private var roundness: RoundnessLevel { store.settings.roundness }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("add.title"))
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Theme.text)
                Text(L("add.subtitle"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textMuted)
            }

            // Zone de dépôt / sélection du dossier ou archive
            HStack(spacing: 14) {
                let pair = Theme.pastelPair(.cyan)
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(pair.bg)
                    .frame(width: 38, height: 38)
                    .overlay(
                        Image(systemName: "folder")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(pair.fg)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(folderPath.isEmpty ? L("add.dropEmpty") : AppPaths.displayPath(stagedArchive?.path ?? folderPath))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(detectionSubtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.textMuted)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                HStack(spacing: 8) {
                    Button {
                        runAutoConfig()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "wand.and.stars")
                            Text(L("hero.autoConfig"))
                        }
                    }
                    .buttonStyle(FlatButtonStyle(.primary, height: 30, radius: roundness.buttonRadius, horizontalPadding: 12))
                    .disabled(folderPath.isEmpty && title.trimmingCharacters(in: .whitespaces).isEmpty)

                    Button(L("add.change")) {
                        pickSourceFolderOrArchive()
                    }
                    .buttonStyle(FlatButtonStyle(.secondary, height: 30, radius: roundness.buttonRadius, horizontalPadding: 12))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.border, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            )

            if let note = autoConfigNote {
                HStack(spacing: 7) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.ok)
                    Text(note)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.text)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .flatSurface(fill: Theme.cardAlt, radius: 9)
            }

            if let err = errorMessage {
                Text(err)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.danger)
            }

            // Formulaire 2 colonnes équilibrées
            Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    formField(L("add.name")) {
                        TextField(L("add.namePlaceholder"), text: $title)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5))
                            .foregroundStyle(Theme.text)
                    }
                    formField(L("add.exe")) {
                        Picker("", selection: $selectedExecutable) {
                            Text(L("add.exePrompt")).tag("")
                            ForEach(detectedExecutables, id: \.self) { exe in
                                Text(exe).tag(exe)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                GridRow {
                    formField(L("add.preset")) {
                        Picker("", selection: Binding(get: { preset }, set: { preset = $0; presetChosen = true })) {
                            ForEach(HardwarePreset.allCases) { p in
                                Text(L(p.localizationKey)).tag(p)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    HStack(spacing: 8) {
                        formField(L("add.genre")) {
                            TextField("FPS", text: Binding(get: { genreLabel(genre) }, set: { genre = $0 }))
                                .textFieldStyle(.plain)
                                .font(.system(size: 12.5))
                                .foregroundStyle(Theme.text)
                        }
                        formField(L("add.year")) {
                            TextField("1994", text: $yearText)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12.5).monospacedDigit())
                                .foregroundStyle(Theme.text)
                        }
                        .frame(width: 90)
                    }
                }

                GridRow {
                    formField(L("add.cdImage")) {
                        HStack {
                            Text(cdImagePath.isEmpty ? L("add.cdNone") : URL(fileURLWithPath: cdImagePath).lastPathComponent)
                                .font(.system(size: 12))
                                .foregroundStyle(cdImagePath.isEmpty ? Theme.textMuted : Theme.text)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Button(L("add.change")) {
                                pickCDImage()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.accentText)
                        }
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        Text(L("add.color"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Theme.textMuted)
                            .padding(.leading, 2)
                        HStack(spacing: 8) {
                            ForEach(PastelColor.allCases) { c in
                                let pair = Theme.pastelPair(c)
                                Button {
                                    color = c
                                } label: {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(pair.bg)
                                        .frame(width: 28, height: 28)
                                        .overlay(
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 12, weight: .bold))
                                                .foregroundStyle(pair.fg)
                                                .opacity(color == c ? 1 : 0)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .frame(height: 34)
                    }
                }
            }

            HStack {
                Text(L("add.hint"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textMuted)
                Spacer()
                HStack(spacing: 8) {
                    Button(L("add.cancel")) { dismiss() }
                        .buttonStyle(FlatButtonStyle(.secondary, height: 34, radius: roundness.buttonRadius, horizontalPadding: 16))
                    Button(L("add.submit")) { submit() }
                        .buttonStyle(FlatButtonStyle(.primary, height: 34, radius: roundness.buttonRadius, horizontalPadding: 16))
                        .disabled(folderPath.isEmpty || title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 26)
        .padding(.top, 24)
        .padding(.bottom, 20)
        .frame(width: 720)
        .onDisappear { discardStaging() }
        .onAppear {
            if let initial = initialFolderURL {
                handleSelectedURL(initial)
            }
        }
    }

    private var detectionSubtitle: String {
        if folderPath.isEmpty { return L("add.dropHint") }
        if detectedExecutables.isEmpty { return L("add.noExe") }
        let preview = detectedExecutables.prefix(3).joined(separator: ", ")
        return L("add.detected", detectedExecutables.count, preview)
    }

    private func formField<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Theme.textMuted)
                .padding(.leading, 2)
            content()
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(
                    RoundedRectangle(cornerRadius: roundness.buttonRadius, style: .continuous)
                        .fill(Theme.field)
                )
        }
    }

    private func pickSourceFolderOrArchive() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.folder, .zip]
        if panel.runModal() == .OK, let url = panel.url {
            handleSelectedURL(url)
        }
    }

    private func pickCDImage() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        let iso = UTType(filenameExtension: "iso") ?? .data
        let cue = UTType(filenameExtension: "cue") ?? .data
        panel.allowedContentTypes = [iso, cue]
        if panel.runModal() == .OK, let url = panel.url {
            cdImagePath = url.path
        }
    }

    private func handleSelectedURL(_ url: URL) {
        errorMessage = nil
        pendingProfile = nil
        var resolvedFolder = url
        discardStaging()
        if url.pathExtension.lowercased() == "zip" {
            do {
                let staging = FileManager.default.temporaryDirectory.appendingPathComponent("mDOSBOX-add-\(UUID().uuidString)", isDirectory: true)
                stagingDir = staging
                resolvedFolder = try LibraryStore.extractZipArchive(url, into: staging)
                stagedArchive = url
            } catch {
                errorMessage = error.localizedDescription
                return
            }
        }
        folderPath = resolvedFolder.path
        let detailed = LibraryStore.scanExecutablesDetailed(in: resolvedFolder.path)
        let dosCompatible = detailed.filter { $0.format.isDOSCompatible }
        detectedExecutables = dosCompatible.isEmpty ? detailed.map(\.relativePath) : dosCompatible.map(\.relativePath)
        selectedExecutable = detectedExecutables.first ?? ""

        // Vérifier s'il s'agit d'un dossier GOG DOS (dosbox_*_single.conf)
        if let gog = DOSExecutableInspector.parseGOGConf(in: resolvedFolder) {
            if let gogExe = gog.executable, !gogExe.isEmpty {
                if !detectedExecutables.contains(gogExe) {
                    detectedExecutables.insert(gogExe, at: 0)
                }
                selectedExecutable = gogExe
            }
            if let relCD = gog.cdImageRelativePath {
                let fullCD = resolvedFolder.appendingPathComponent(relCD).path
                if FileManager.default.fileExists(atPath: fullCD) {
                    cdImagePath = fullCD
                }
            }
        }

        // Alerte immédiate si seuls des exécutables Windows PE / NE sont présents
        if dosCompatible.isEmpty, let firstNonDOS = detailed.first {
            if firstNonDOS.format == .windowsPE {
                errorMessage = L("err.windowsPE", firstNonDOS.relativePath)
            } else if firstNonDOS.format == .windowsNE {
                errorMessage = L("err.windowsNE", firstNonDOS.relativePath)
            }
        }

        if title.trimmingCharacters(in: .whitespaces).isEmpty {
            title = resolvedFolder.lastPathComponent
        }
        if errorMessage == nil {
            runAutoConfig()
        }
    }

    private func runAutoConfig() {
        var draft = GameProfile(
            title: title,
            studio: studio,
            year: Int(yearText) ?? 1994,
            genre: genre,
            color: color,
            folderPath: folderPath,
            cdImagePath: cdImagePath.isEmpty ? nil : cdImagePath,
            executable: selectedExecutable,
            shader: store.settings.defaultShader,
            fullscreen: store.settings.defaultFullscreen
        )
        presetChosen = false
        let match = GameDatabase.shared.applyAutoConfig(to: &draft, hasMt32Roms: engine.hasMt32Roms)
        pendingProfile = draft

        switch match {
        case .exact(let entry, let mt32Fallback):
            title = draft.title
            studio = draft.studio
            genre = draft.genre
            yearText = String(draft.year)
            color = draft.color
            if !draft.executable.isEmpty {
                if !detectedExecutables.contains(draft.executable) {
                    detectedExecutables.insert(draft.executable, at: 0)
                }
                selectedExecutable = draft.executable
            }
            var msg = L("autoconf.matched", entry.title, "\(entry.year)")
            if mt32Fallback { msg += " · " + L("autoconf.mt32Fallback") }
            autoConfigNote = msg

        case .engineFamily(let name, let p, let mt32Fallback):
            preset = p
            var msg = L("autoconf.engineFallback", name)
            if mt32Fallback { msg += " · " + L("autoconf.mt32Fallback") }
            autoConfigNote = msg

        case .genericBalanced:
            preset = .auto
            autoConfigNote = L("autoconf.notFound")
        }
    }

    private func discardStaging() {
        if let staging = stagingDir { try? FileManager.default.removeItem(at: staging) }
        stagingDir = nil
        stagedArchive = nil
    }

    private func submit() {
        var game = pendingProfile ?? GameProfile(title: title, folderPath: folderPath)
        game.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        game.studio = studio.trimmingCharacters(in: .whitespacesAndNewlines)
        game.genre = genre.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "DOS" : genre
        game.year = Int(yearText) ?? 1994
        game.color = color
        game.folderPath = folderPath
        game.cdImagePath = cdImagePath.isEmpty ? nil : cdImagePath
        game.executable = selectedExecutable
        // Un préréglage choisi à la main l'emporte sur Config Auto.
        if presetChosen {
            preset.apply(to: &game)
        } else if pendingProfile == nil {
            preset.apply(to: &game)
            game.shader = store.settings.defaultShader
            game.fullscreen = store.settings.defaultFullscreen
        }
        if stagedArchive != nil, let staging = stagingDir {
            do {
                let destRoot = URL(fileURLWithPath: AppPaths.expandTilde(store.settings.defaultDOSFolder), isDirectory: true)
                let installed = try LibraryStore.installExtracted(URL(fileURLWithPath: folderPath, isDirectory: true), from: staging, into: destRoot)
                // Une image CD contenue dans l'archive suit le dossier.
                if let cd = game.cdImagePath {
                    let prefix = URL(fileURLWithPath: folderPath).resolvingSymlinksInPath().path + "/"
                    let full = URL(fileURLWithPath: cd).resolvingSymlinksInPath().path
                    if full.hasPrefix(prefix) { game.cdImagePath = installed.appendingPathComponent(String(full.dropFirst(prefix.count))).path }
                }
                game.folderPath = installed.path
            } catch {
                errorMessage = error.localizedDescription
                return
            }
        }
        store.addGame(game)
        _ = engine.syncConfFile(for: game, settings: store.settings)
        dismiss()
    }
}
