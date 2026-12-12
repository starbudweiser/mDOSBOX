import AppKit
import SwiftUI
import mDOSBOXCore

struct MediaSavesView: View {
    @ObservedObject var store: LibraryStore
    let game: GameProfile
    let onBack: () -> Void

    @State private var mediaItems: [MediaItem] = []
    @State private var snapshots: [SaveSnapshot] = []
    @State private var snapshotToRestore: SaveSnapshot?
    @State private var errorMessage: String?

    private var roundness: RoundnessLevel { store.settings.roundness }
    private var imageCount: Int { mediaItems.filter { $0.kind == .image }.count }
    private var videoCount: Int { mediaItems.filter { $0.kind == .video }.count }

    var body: some View {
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

            // Grille captures (3 colonnes)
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
                .frame(height: 156)
                .flatSurface(fill: Theme.card, radius: roundness.cardRadius)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(mediaItems) { item in
                            shotCard(item)
                        }
                    }
                }
                .frame(height: 174)
            }

            // Instantanés des sauvegardes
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
                    Text(AppPaths.displayPath(AppPaths.backupsDir(for: game.id).path))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.accentText)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Button(L("media.snapshot")) {
                        createSnapshot()
                    }
                    .buttonStyle(FlatButtonStyle(.primary, height: 28, radius: roundness.buttonRadius, horizontalPadding: 12))
                }

                if let err = errorMessage {
                    Text(err)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.danger)
                }

                if snapshots.isEmpty {
                    Text(L("media.savesEmpty"))
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.textMuted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else {
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(snapshots) { snap in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(snap.name)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .foregroundStyle(Theme.text)
                                        Text("\(formatDate(snap.date)) · \(formatBytes(snap.sizeBytes))")
                                            .font(.system(size: 11.5).monospacedDigit())
                                            .foregroundStyle(Theme.textMuted)
                                    }
                                    Spacer()
                                    HStack(spacing: 6) {
                                        Button(L("media.restore")) {
                                            snapshotToRestore = snap
                                        }
                                        .buttonStyle(FlatButtonStyle(.secondary, height: 26, radius: roundness.buttonRadius))

                                        Button(L("media.delete")) {
                                            try? MediaAndSavesManager.deleteSnapshot(snap)
                                            refresh()
                                        }
                                        .buttonStyle(FlatButtonStyle(.danger, height: 26, radius: roundness.buttonRadius))
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: roundness.buttonRadius, style: .continuous)
                                        .fill(Theme.cardAlt)
                                )
                            }
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .flatSurface(fill: Theme.card, radius: roundness.cardRadius)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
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
                        .frame(width: 248, height: 116)
                        .clipped()
                } else {
                    ZStack {
                        Theme.codeBg
                        Image(systemName: item.kind == .video ? "film" : "photo")
                            .font(.system(size: 24))
                            .foregroundStyle(Theme.textMuted)
                    }
                    .frame(width: 248, height: 116)
                }

                Text(item.url.pathExtension.uppercased())
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.black.opacity(0.72)))
                    .padding(8)
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("\(formatDate(item.date)) · \(formatBytes(item.sizeBytes))")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(Theme.textMuted)
                }
                Spacer(minLength: 6)
                Button(item.kind == .video ? L("media.play") : L("media.open")) {
                    NSWorkspace.shared.open(item.url)
                }
                .buttonStyle(FlatButtonStyle(.secondary, height: 24, radius: roundness.buttonRadius, horizontalPadding: 9))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(width: 248)
        }
        .flatSurface(fill: Theme.card, radius: roundness.cardRadius)
    }

    private func refresh() {
        mediaItems = MediaAndSavesManager.listMedia(for: game.id)
        snapshots = MediaAndSavesManager.listSnapshots(for: game.id)
    }

    private func createSnapshot() {
        errorMessage = nil
        do {
            _ = try MediaAndSavesManager.createSnapshot(for: game)
            refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func formatDate(_ d: Date) -> String {
        let df = DateFormatter()
        df.dateStyle = .short
        df.timeStyle = .short
        return df.string(from: d)
    }

    private func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
