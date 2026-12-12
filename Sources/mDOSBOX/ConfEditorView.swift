import AppKit
import SwiftUI
import mDOSBOXCore

struct ConfEditorView: View {
    @ObservedObject var store: LibraryStore
    @ObservedObject var engine: EngineManager
    let game: GameProfile
    let onBack: () -> Void

    @State private var text: String = ""
    @State private var selectedSection: String = "[render]"
    @State private var savedBanner: Bool = false

    private var roundness: RoundnessLevel { store.settings.roundness }
    private var sections: [ConfSection] { ConfGenerator.parseSections(from: text) }
    private var gameLogs: [String] { engine.logsByGame[game.id] ?? [] }

    var body: some View {
        HStack(spacing: 10) {
            // Navigation des sections .conf
            VStack(alignment: .leading, spacing: 4) {
                Text(L("conf.sections").uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(0.5)
                    .foregroundStyle(Theme.textMuted)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)

                ScrollView {
                    VStack(spacing: 3) {
                        ForEach(sections) { sec in
                            Button {
                                selectedSection = sec.name
                            } label: {
                                HStack {
                                    Text(sec.name)
                                        .font(.system(size: 12, weight: selectedSection == sec.name ? .semibold : .regular, design: .monospaced))
                                    Spacer()
                                    Text("\(sec.lineCount)")
                                        .font(.system(size: 11).monospacedDigit())
                                        .foregroundStyle(Theme.textMuted)
                                }
                                .foregroundStyle(selectedSection == sec.name ? Theme.text : Theme.textMuted)
                                .padding(.horizontal, 10)
                                .frame(height: 30)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(selectedSection == sec.name ? Theme.selected : Color.clear)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(width: 200)
            .flatSurface(fill: Theme.card, radius: roundness.cardRadius)

            // Colonne droite : Éditeur + Journal
            VStack(spacing: 10) {
                VStack(spacing: 0) {
                    HStack {
                        Text(AppPaths.displayPath(AppPaths.confFile(for: game.id).path))
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(Theme.accentText)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        if savedBanner {
                            Text(L("conf.saved"))
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(Theme.ok)
                                .padding(.trailing, 6)
                        }
                        Button(L("conf.reset")) { resetConf() }
                            .buttonStyle(FlatButtonStyle(.secondary, height: 26, radius: roundness.buttonRadius))
                        Button(L("conf.save")) { saveConf() }
                            .buttonStyle(FlatButtonStyle(.primary, height: 26, radius: roundness.buttonRadius))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Theme.card)

                    Divider().overlay(Theme.borderSubtle)

                    TextEditor(text: $text)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Theme.text)
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .background(Theme.codeBg)
                }
                .clipShape(RoundedRectangle(cornerRadius: roundness.cardRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: roundness.cardRadius, style: .continuous)
                        .strokeBorder(Theme.border, lineWidth: 0.5)
                )

                // Journal DOSBox Staging
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L("conf.logTitle"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.text)
                        Spacer()
                        Button(L("conf.copy")) {
                            let pasteboard = NSPasteboard.general
                            pasteboard.clearContents()
                            pasteboard.setString(gameLogs.joined(separator: "\n"), forType: .string)
                        }
                        .buttonStyle(FlatButtonStyle(.secondary, height: 24, radius: roundness.buttonRadius, horizontalPadding: 9))
                        .disabled(gameLogs.isEmpty)

                        Button(L("conf.clear")) {
                            engine.clearLogs(for: game.id)
                        }
                        .buttonStyle(FlatButtonStyle(.secondary, height: 24, radius: roundness.buttonRadius, horizontalPadding: 9))
                        .disabled(gameLogs.isEmpty)
                    }

                    ScrollView {
                        if gameLogs.isEmpty {
                            Text(L("conf.logEmpty"))
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(Theme.textMuted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, 4)
                        } else {
                            LazyVStack(alignment: .leading, spacing: 3) {
                                ForEach(Array(gameLogs.enumerated()), id: \.offset) { _, line in
                                    Text(line)
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(logColor(for: line))
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(height: 168)
                .flatSurface(fill: Theme.card, radius: roundness.cardRadius)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .flatSurface(fill: Theme.mainBg, radius: roundness.cardRadius, borderColor: Theme.border)
        .onAppear { loadConf() }
        .onChange(of: game.id) { _, _ in loadConf() }
    }

    private func loadConf() {
        text = engine.readConfText(for: game, settings: store.settings)
        selectedSection = sections.first?.name ?? "[render]"
        savedBanner = false
    }

    private func saveConf() {
        try? engine.writeCustomConfText(text, for: game.id)
        var updated = game
        updated.customConfOverride = true
        store.updateGame(updated)
        savedBanner = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { savedBanner = false }
    }

    private func resetConf() {
        var updated = game
        updated.customConfOverride = false
        store.updateGame(updated)
        _ = engine.syncConfFile(for: updated, settings: store.settings)
        text = engine.readConfText(for: updated, settings: store.settings)
        savedBanner = false
    }

    private func logColor(for line: String) -> Color {
        let up = line.uppercased()
        if up.contains("ERROR") || up.contains("ERR:") || up.contains("FAIL") { return Theme.danger }
        if up.contains("MOUNT") || up.contains("FLUIDSYNTH") || up.contains("MT32") { return Theme.ok }
        if up.contains("DOSBOX") || up.contains("LANCEMENT") { return Theme.text }
        return Theme.textMuted
    }
}
