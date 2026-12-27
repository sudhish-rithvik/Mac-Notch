import SwiftUI

/// What the version that runs brought (`ReleaseNotes.current`), in the notch after an update, as high
/// as its rows want (`IslandLayout.size(for:)`), on the island's own surface: by topic as a release's notes are, full rows
/// of three cards. Written with the `whats-new` skill at each release. Kept open until Done (or a click elsewhere).
struct WhatsNewPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.panelHiding) private var panelHiding

    var body: some View {
        WhatsNewContent { model.controller.collapse() }
            .onChange(of: panelHiding?.isHidden == true) { _, hidden in
                // Opened again: on the highlights, the first topic behind them.
                guard hidden else { return }
                model.whatsNewSection = ReleaseNotes.current.sections.first ?? .new
                model.whatsNewDetails = false
            }
    }
}

/// The highlights first (`WhatsNewHighlights`), then from More Details the topics and their cards.
struct WhatsNewContent: View {
    let close: () -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.islandGlassStyle) private var glassStyle

    var body: some View {
        let notes = ReleaseNotes.current
        Group {
            if model.whatsNewDetails || notes.highlights.isEmpty {
                InfoPageShell(topics: notes.sections, title: \.title, label: "What's new in Mac-Notch \(notes.version)",
                              opening: model.whatsNewSection,
                              back: notes.highlights.isEmpty ? nil : { show(details: false) }, picked: { section in
                    // The window unfolds and folds to the topic's rows, as Widgets' stage does for Size.
                    withAnimation(.spring(Self.unfold)) { model.whatsNewSection = section }
                }, close: close) { section in
                    Topic(notes: notes, section: section)
                }
                .transition(.opacity)
            } else {
                WhatsNewHighlights(notes: notes, more: { show(details: true) }, close: close)
                    .transition(.opacity)
            }
        }
        // Keep the glass visible while separating the notes from text in the window behind them.
        // The panel clips this shade to the island, including the margins outside the cards.
        .background {
            if glassStyle == .liquidGlass {
                Color.black.opacity(0.36).padding(-40)
            }
        }
    }

    private static let unfold = Spring(duration: 0.55, bounce: 0.12)

    /// The window unfolds to the first topic's rows, or folds back to the highlights'.
    private func show(details: Bool) {
        withAnimation(.spring(Self.unfold)) {
            model.whatsNewSection = ReleaseNotes.current.sections.first ?? .new
            model.whatsNewDetails = details
        }
    }
}

/// A topic's rows, all as high: every tab looks the same, whatever its cards say.
private struct Topic: View {
    let notes: ReleaseNotes
    let section: ReleaseNotes.Section

    var body: some View {
        let stats = section == .performance ? notes.stats : []
        VStack(spacing: InfoRow<EmptyView>.spacing) {
            if !stats.isEmpty {
                InfoRow {
                    ForEach(stats) { stat in
                        InfoStat(title: stat.title, symbol: stat.symbol, tint: stat.tint, value: stat.value, detail: stat.detail)
                            .infoColumns()
                    }
                }
            }
            InfoCardGrid(cards: notes.items(section), columns: notes.columns(section))
        }
        .environment(\.infoRowHeight, ReleaseNotes.rowHeight(rows: notes.rows(section)))
        // From the same top on every tab.
        .frame(height: ReleaseNotes.cardsHeight(rows: notes.rows(section)), alignment: .top)
    }
}
