import SwiftUI

/// The look of What's New (`WhatsNewPage`): the version, a bar of topics
/// and Done over a page of cards. Two fingers sideways are left to whatever
/// is around it: only the bar changes the topic.
struct InfoPageShell<Topic: Hashable & Identifiable, Page: View>: View {
    /// From the page's edge to its cards, past its own padding.
    private static var inset: CGFloat { 4 }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        return "Version \(info?["CFBundleShortVersionString"] as? String ?? "") (\(info?["CFBundleVersion"] as? String ?? ""))"
    }

    let topics: [Topic]
    let title: (Topic) -> String
    let label: LocalizedStringKey
    /// The topic shown until the bar picks another; nil: the first.
    var opening: Topic?
    /// A back button before the version (What's New's cards, back to its highlights).
    var back: (() -> Void)?
    /// The bar picked another topic.
    var picked: (Topic) -> Void = { _ in }
    let close: () -> Void
    @ViewBuilder let page: (Topic) -> Page

    @State private var chosen: Topic?
    private var shown: Topic? {
        (chosen ?? opening).flatMap { topics.contains($0) ? $0 : nil } ?? topics.first
    }
    private var topic: Binding<Topic?> {
        Binding(get: { shown }, set: { new in
            withAnimation(.smooth(duration: 0.25)) { chosen = new }
            if let new { picked(new) }
        })
    }

    var body: some View {
        VStack(spacing: Metrics.Spacing.small) {
            ZStack {
                if topics.count > 1 {
                    Picker("Topic", selection: topic) {
                        ForEach(topics) { Text(title($0)).tag(Optional($0)) }
                    }
                    .choiceBar()
                    .labelsHidden()
                    .fixedSize()
                }
                HStack {
                    if let back {
                        Button("Highlights", systemImage: "chevron.left", action: back)
                            .buttonStyle(.glass)
                            .buttonBorderShape(.circle)
                            .labelStyle(.iconOnly)
                            .help("Back to the highlights")
                    }
                    Text(verbatim: Self.version)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: Metrics.Spacing.small)
                    Button("Done", systemImage: "checkmark", action: close)
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)
                        .labelStyle(.iconOnly)
                        .help("Close")
                }
            }
            GeometryReader { proxy in
                let column = (proxy.size.width - 2 * Self.inset - 2 * InfoRow<EmptyView>.spacing) / 3
                Group { if let shown { page(shown) } }
                    .environment(\.infoColumn, column)
                    .environment(\.infoPageWidth, proxy.size.width - 2 * Self.inset)
                    .padding(Self.inset)
                    .id(shown)
                    .transition(.opacity)
            }
        }
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(label))
    }
}

/// A card of text: a symbol and title over a line or two.
nonisolated struct InfoCard: Identifiable, Sendable {
    let symbol: String
    let tint: Color
    let title: String
    let detail: String

    var id: String { title }
}

/// Cards in full rows, `columns` to a row.
struct InfoCardGrid: View {
    let cards: [InfoCard]
    /// Cards in a row; not three: the page's width shared by as many (`infoPageWidth`).
    var columns = 3

    @Environment(\.infoPageWidth) private var pageWidth
    @Environment(\.infoColumn) private var column

    var body: some View {
        let spacing = InfoRow<EmptyView>.spacing
        VStack(spacing: spacing) {
            ForEach(Array(stride(from: 0, to: cards.count, by: columns)), id: \.self) { start in
                InfoRow {
                    ForEach(cards[start..<min(start + columns, cards.count)]) { card in
                        InfoWidget(title: card.title, symbol: card.symbol, tint: card.tint) {
                            Text(card.detail)
                                .font(.system(size: 14.5))
                                .foregroundStyle(.white.opacity(0.72))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .infoColumns()
                    }
                    ForEach(cards.count..<max(cards.count, start + columns), id: \.self) { _ in
                        Color.clear.infoColumns()
                    }
                }
            }
        }
        .environment(\.infoColumn, columns == 3 || pageWidth <= 0 ? column
                     : (pageWidth - spacing * CGFloat(columns - 1)) / CGFloat(columns))
    }
}

extension EnvironmentValues {
    /// One of the page's three columns.
    @Entry var infoColumn: CGFloat = 300
    /// The page's width inside its insets, for a grid of its own columns (`InfoCardGrid`).
    @Entry var infoPageWidth: CGFloat = 0
    /// How high every row is (`WhatsNewPage`); nil: as the room falls.
    @Entry var infoRowHeight: CGFloat?
    /// The cards' corner: concentric with the page they lie in (`AppInfoMenu`).
    @Entry var infoCardRadius: CGFloat = 20
}

/// A row of cards on the page's three columns, as tall as the room it is given. (A `Grid` took its
/// columns from its texts' single-line widths, wider than the page.)
struct InfoRow<Content: View>: View {
    static var spacing: CGFloat { 12 }

    @ViewBuilder var content: Content
    @Environment(\.infoRowHeight) private var height

    var body: some View {
        HStack(alignment: .top, spacing: Self.spacing) { content }
            .frame(minHeight: height, maxHeight: height ?? .infinity)
    }
}

extension View {
    /// `columns` of the page's three columns wide.
    func infoColumns(_ columns: CGFloat = 1) -> some View {
        modifier(InfoColumns(columns: columns))
    }
}

private struct InfoColumns: ViewModifier {
    let columns: CGFloat
    @Environment(\.infoColumn) private var column

    func body(content: Content) -> some View {
        content
            .frame(width: column * columns + InfoRow<EmptyView>.spacing * (columns - 1))
            .frame(maxHeight: .infinity)
    }
}

/// A card of the page, rounded as the island's widgets are.
struct InfoWidget<Content: View>: View {
    var title: String?
    var symbol: String?
    var tint: Color = .white
    @ViewBuilder var content: Content

    @Environment(\.infoCardRadius) private var radius

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                HStack(spacing: 8) {
                    if let symbol {
                        Image(systemName: symbol).foregroundStyle(tint)
                    }
                    Text(title).foregroundStyle(.white.opacity(0.78))
                }
                .font(.system(size: 16, weight: .semibold))
            }
            content
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .infoTileBackground(radius: radius)
    }
}

extension View {
    /// An info or What's New card's background: on Clear, a tile of Control Center's glass exactly as
    /// the widgets' (`WidgetSurface`, asked for Dec 1); elsewhere a faint plate with a faint edge.
    func infoTileBackground(radius: CGFloat) -> some View {
        modifier(InfoTileBackground(radius: radius))
    }
}

private struct InfoTileBackground: ViewModifier {
    let radius: CGFloat
    @Environment(\.widgetsOnCenterGlass) private var onCenterGlass

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                if onCenterGlass {
                    shape.fill(.black.opacity(IslandGlassStyle.tileDim)).glassEffect(IslandGlassStyle.controlCenterGlass, in: shape)
                } else {
                    shape.fill(.white.opacity(0.07))
                }
            }
            .overlay { shape.strokeBorder(.white.opacity(onCenterGlass ? 0 : 0.08)) }
    }
}

/// A large number and what it is.
struct InfoStat: View {
    let title: String
    let symbol: String
    let tint: Color
    let value: String
    let detail: String
    /// Rows of a set height (`WhatsNewPage`): the number fits in one.
    @Environment(\.infoRowHeight) private var rowHeight

    var body: some View {
        InfoWidget(title: title, symbol: symbol, tint: tint) {
            Text(value)
                .font(.system(size: rowHeight == nil ? 46 : 38, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(detail)
                .font(.system(size: 14.5))
                .foregroundStyle(.white.opacity(0.68))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
