import AppKit
import SwiftUI
import mDOSBOXCore

struct MediaSavesView: View {
    @ObservedObject var store: LibraryStore
    let game: GameProfile
    let onBack: () -> Void

    @State private var mediaItems: [MediaItem] = []
    @State private var audioItems: [SaveSnapshot] = []
    @State private var snapshots: [SaveSnapshot] = []
    @State private var snapshotToRestore: SaveSnapshot?
    @State private var errorMessage: String?
    @State private var snapshotRunning = false

    @State private var ocrText: String?
    @State private var ocrRunning = false
    @State private var notebookText = ""
    @State private var notebookSavedFlash = false

    private var roundness: RoundnessLevel { store.settings.roundness }
    private var imageCount: Int { mediaItems.filter { $0.kind == .image }.count }
    private var videoCount: Int { mediaItems.filter { $0.kind == .video }.count }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                // En-tête captures
                HStack {
                    HStack(spacing: 10) {
                        Text(L("media.shotsTitle"))
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(Theme.text)
                        Text(L("media.shotsHint"))
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.textMuted)
                    }
                    Spacer()
                    Text(L("foot.captures.summary", imageCount, videoCount))
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Theme.ok)
                        .padding(.horizontal, 10)
                        .frame(height: 22)
                        .background(Capsule().fill(Theme.ctl))
                    Button(L("media.reveal")) {
                        let dir = AppPaths.capturesDir(for: game.id)
                        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(dir)
                    }
                    .buttonStyle(FlatButtonStyle(.secondary, height: 26, radius: roundness.buttonRadius))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .flatSurface(fill: Theme.card, radius: roundness.cardRadius)

                // Grille captures + OCR Vision hors ligne
                if mediaItems.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 22))
                            .foregroundStyle(Theme.textMuted)
                        Text(L("media.shotsEmpty"))
                            .font(.system(size: 12.5))
                            .foregroundStyle(Theme.textMuted)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 128)
                    .flatSurface(fill: Theme.card, radius: roundness.cardRadius)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(mediaItems) { item in
                                shotCard(item)
                            }
                        }
                    }
                    .frame(height: 178)
                }

                // Résultat OCR Vision (si demandé)
                if ocrRunning || ocrText != nil {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(L("ocr.title"))
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(Theme.accentText)
                            Spacer()
                            if let txt = ocrText, !txt.isEmpty {
                                Button(L("ocr.copy")) {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(txt, forType: .string)
                                }
                                .buttonStyle(FlatButtonStyle(.secondary, height: 24, radius: roundness.buttonRadius))
                            }
                            Button("✕") { ocrText = nil }
                                .buttonStyle(FlatButtonStyle(.secondary, height: 24, radius: roundness.buttonRadius, fixedWidth: 26))
                        }
                        if ocrRunning {
                            ProgressView().controlSize(.small)
                        } else {
                            Text((ocrText ?? "").isEmpty ? L("ocr.empty") : (ocrText ?? ""))
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(Theme.text)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(12)
                    .flatSurface(fill: Theme.card, radius: roundness.cardRadius)
                }

                // Deux colonnes : Instantanés Time Machine & Carnet d'Enquête + OST
                HStack(alignment: .top, spacing: 12) {
                    // Instantanés des sauvegardes (Time Machine)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L("media.savesTitle"))
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(Theme.text)
                                Text(L("media.savesHint"))
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(Theme.textMuted)
                            }
                            Spacer()
                            Button(L("media.snapshot")) {
                                createSnapshot()
                            }
                            .disabled(snapshotRunning)
                            .buttonStyle(FlatButtonStyle(.primary, height: 28, radius: roundness.buttonRadius, horizontalPadding: 12))
                        }

                        if let err = errorMessage {
                            Text(err)
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.danger)
                        }

                        if snapshots.isEmpty {
                            Text(L("media.savesEmpty"))
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textMuted)
                                .frame(maxWidth: .infinity, minHeight: 90, alignment: .center)
                        } else {
                            VStack(spacing: 8) {
                                ForEach(snapshots) { snap in
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(snap.name)
                                                .font(.system(size: 12, weight: .semibold))
                                                .foregroundStyle(Theme.text)
                                                .lineLimit(1)
                                            Text("\(formatDate(snap.date)) · \(formatBytes(snap.sizeBytes))")
                                                .font(.system(size: 11).monospacedDigit())
                                                .foregroundStyle(Theme.textMuted)
                                        }
                                        Spacer()
                                        HStack(spacing: 6) {
                                            Button(L("media.restore")) {
                                                snapshotToRestore = snap
                                            }
                                            .buttonStyle(FlatButtonStyle(.secondary, height: 24, radius: roundness.buttonRadius))

                                            Button(L("media.delete")) {
                                                try? MediaAndSavesManager.deleteSnapshot(snap)
                                                refresh()
                                            }
                                            .buttonStyle(FlatButtonStyle(.danger, height: 24, radius: roundness.buttonRadius))
                                        }
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(
                                        RoundedRectangle(cornerRadius: roundness.buttonRadius, style: .continuous)
                                            .fill(Theme.cardAlt)
                                    )
                                }
                            }
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .flatSurface(fill: Theme.card, radius: roundness.cardRadius)

                    // Colonne droite : Carnet d'Enquête + OST WAV
                    VStack(spacing: 12) {
                        // Carnet d'Enquête
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(L("notebook.title"))
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(Theme.text)
                                Spacer()
                                if notebookSavedFlash {
                                    Text(L("notebook.saved"))
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(Theme.ok)
                                }
                                Button(L("conf.save")) {
                                    store.saveNotebookText(notebookText, for: game.id)
                                    notebookSavedFlash = true
                                }
                                .buttonStyle(FlatButtonStyle(.secondary, height: 24, radius: roundness.buttonRadius))
                            }
                            TextEditor(text: $notebookText)
                                .font(.system(size: 12, design: .monospaced))
                                .scrollContentBackground(.hidden)
                                .padding(8)
                                .frame(minHeight: 110)
                                .background(
                                    RoundedRectangle(cornerRadius: roundness.buttonRadius, style: .continuous)
                                        .fill(Theme.codeBg)
                                )
                                .onChange(of: notebookText) { _, newVal in
                                    notebookSavedFlash = false
                                    store.saveNotebookText(newVal, for: game.id)
                                }
                        }
                        .padding(14)
                        .flatSurface(fill: Theme.card, radius: roundness.cardRadius)

                        // Enregistrements audio OST (.WAV)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(L("ost.title"))
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(Theme.text)
                                    Text(L("ost.hint"))
                                        .font(.system(size: 11))
                                        .foregroundStyle(Theme.textMuted)
                                }
                                Spacer()
                            }
                            if audioItems.isEmpty {
                                Text(L("ost.empty"))
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.textMuted)
                            } else {
                                VStack(spacing: 6) {
                                    ForEach(audioItems) { rec in
                                        HStack {
                                            Text(rec.name)
                                                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                                .foregroundStyle(Theme.text)
                                                .lineLimit(1)
                                            Spacer()
                                            Text(formatBytes(rec.sizeBytes))
                                                .font(.system(size: 11).monospacedDigit())
                                                .foregroundStyle(Theme.textMuted)
                                            Button(L("media.play")) {
                                                NSWorkspace.shared.open(rec.url)
                                            }
                                            .buttonStyle(FlatButtonStyle(.secondary, height: 24, radius: roundness.buttonRadius))
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(
                                            RoundedRectangle(cornerRadius: roundness.buttonRadius, style: .continuous)
                                                .fill(Theme.cardAlt)
                                        )
                                    }
                                }
                            }
                        }
                        .padding(14)
                        .flatSurface(fill: Theme.card, radius: roundness.cardRadius)
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .flatSurface(fill: Theme.mainBg, radius: roundness.cardRadius, borderColor: Theme.border)
        .onAppear { refresh() }
        .onChange(of: game.id) { _, _ in refresh() }
        .alert(L("media.restoreConfirm.title"), isPresented: Binding(
            get: { snapshotToRestore != nil },
            set: { if !$0 { snapshotToRestore = nil } }
        )) {
            Button(L("add.cancel"), role: .cancel) { snapshotToRestore = nil }
            Button(L("media.restore"), role: .destructive) {
                if let snap = snapshotToRestore {
                    do {
                        try MediaAndSavesManager.restoreSnapshot(snap, into: game)
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
                snapshotToRestore = nil
            }
        } message: {
            Text(L("media.restoreConfirm.msg"))
        }
    }

    private func shotCard(_ item: MediaItem) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                if item.kind == .image, let img = NSImage(contentsOf: item.url) {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 268, height: 116)
                        .clipped()
                } else {
                    ZStack {
                        Theme.codeBg
                        Image(systemName: item.kind == .video ? "film" : "photo")
                            .font(.system(size: 24))
                            .foregroundStyle(Theme.textMuted)
                    }
                    .frame(width: 268, height: 116)
                }

                Text(item.url.pathExtension.uppercased())
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.black.opacity(0.72)))
                    .padding(8)
            }

            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("\(formatDate(item.date)) · \(formatBytes(item.sizeBytes))")
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(Theme.textMuted)
                }
                Spacer(minLength: 4)
                if item.kind == .image {
                    Button("OCR") {
                        runOCR(on: item.url)
                    }
                    .buttonStyle(FlatButtonStyle(.secondary, height: 24, radius: roundness.buttonRadius, horizontalPadding: 8))
                    .help(L("ocr.run"))
                }
                Button(item.kind == .video ? L("media.play") : L("media.open")) {
                    NSWorkspace.shared.open(item.url)
                }
                .buttonStyle(FlatButtonStyle(.secondary, height: 24, radius: roundness.buttonRadius, horizontalPadding: 8))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(width: 268)
        }
        .flatSurface(fill: Theme.card, radius: roundness.cardRadius)
    }

    private func runOCR(on url: URL) {
        ocrRunning = true
        ocrText = nil
        Task {
            let txt = (try? await ScreenOCRService.recognizeText(at: url)) ?? ""
            await MainActor.run {
                ocrRunning = false
                ocrText = txt
            }
        }
    }

    private func refresh() {
        mediaItems = MediaAndSavesManager.listMedia(for: game.id)
        audioItems = MediaAndSavesManager.listAudioRecordings(for: game.id)
        snapshots = MediaAndSavesManager.listSnapshots(for: game.id)
        notebookText = store.loadNotebookText(for: game.id)
    }

    private func createSnapshot() {
        errorMessage = nil
        snapshotRunning = true
        let target = game
        // Hors du fil d'interface : l'archive d'un gros jeu prend du temps.
        Task {
            do {
                _ = try await Task.detached(priority: .userInitiated) {
                    try MediaAndSavesManager.createSnapshot(for: target)
                }.value
                snapshots = MediaAndSavesManager.listSnapshots(for: game.id)
            } catch {
                errorMessage = error.localizedDescription
            }
            snapshotRunning = false
        }
    }

    private func formatDate(_ d: Date) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: Localization.shared.currentLanguage)
        df.dateStyle = .short
        df.timeStyle = .short
        return df.string(from: d)
    }

    private func formatBytes(_ bytes: Int64) -> String {
        bytes.formatted(.byteCount(style: .file).locale(Locale(identifier: Localization.shared.currentLanguage)))
    }
}
