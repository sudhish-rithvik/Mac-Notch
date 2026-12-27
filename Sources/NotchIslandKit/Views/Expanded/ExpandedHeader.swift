import SwiftUI

/// The expanded island's top band, split around the notch: the page picker on the leading side, the pin on the trailing one.
struct ExpandedHeader: View {
    let split: NotchSplit
    let height: CGFloat

    @Environment(AppModel.self) private var model

    var body: some View {
        // Header controls are sized by the notch-height band, whatever the island scale.
        let size = Metrics.Control.size(fittingBand: height)
        NotchSplitBand(split: split, height: height) {
            picker(size)
        } trailing: {
            pin.controlSize(size)
        }
    }

    /// All pages stay in the pill: beside a smaller notch it is the system's mini control, and shrunk only as far as needed.
    private func picker(_ size: ControlSize) -> some View {
        let pages = model.availablePages, room = max(split.earWidth, 1)
        let size = PagePicker.width(pages: pages, size: size) <= room ? size : .mini
        let width = max(PagePicker.width(pages: pages, size: size), 1), fitted = min(width, room)
        return PagePicker(pages: pages)
            .controlSize(size)
            .scaleEffect(fitted / width, anchor: .leading)
            .frame(width: fitted, alignment: .leading)
    }

    private var pin: some View {
        let isPinned = model.island.isPinned
        return Button { model.controller.togglePinned() } label: {
            Label(isPinned ? "Unpin" : "Pin", systemImage: isPinned ? "pin.fill" : "pin")
                .contentTransition(.symbolEffect(.replace))
        }
        // Pinned is a mode, so it reads as an active control, like a CAD toggle that is on.
        .islandButton(.circle, prominent: isPinned)
        .help(isPinned ? "Unpin — close when the pointer leaves" : "Pin — keep open")
    }
}

/// The given pages as the system's tab picker, symbols only (the titles are the tooltips and the
/// accessibility labels).
private struct PagePicker: View {
    let pages: [ExpandedPage]

    @Environment(AppModel.self) private var model
    @Environment(\.controlSize) private var controlSize
    @Environment(\.islandGlassStyle) private var glassStyle
    @Environment(\.headerOnNotchBand) private var onNotchBand

    /// The bar's drawn width per pages and control size. Once it is known, whether it fits is
    /// arithmetic: a `ViewThatFits` measured the system's bar again on every open.
    /// Observed: it is known once the bar has been laid out, and what is laid out by it follows.
    @MainActor @Observable fileprivate final class Widths {
        var values: [WidthKey: CGFloat] = [:]
    }
    private static let widths = Widths()
    fileprivate struct WidthKey: Hashable { let pages: [ExpandedPage], size: ControlSize }

    /// The picker's width with these pages: as measured, or an estimate until it has been shown.
    static func width(pages: [ExpandedPage], size: ControlSize) -> CGFloat {
        if let known = widths.values[WidthKey(pages: pages, size: size)] { return known }
        let count = CGFloat(pages.count), hasWide = pages.contains(.battery)
        return size == .mini ? max(29.5 * count - 12, 0) + (hasWide && pages.count < 4 ? 2 : 0) : count * (hasWide ? 34 : 31)
    }

    var body: some View {
        let island = model.island, key = WidthKey(pages: pages, size: controlSize)
        PageBar(label: "Page", segments: pages.map { .init(title: $0.title, symbol: $0.systemImage) }, selection: Binding {
            // What's New has no segment: none is selected.
            pages.firstIndex(of: model.panelPage) ?? -1
        } set: { index in
            if pages.indices.contains(index) { island.show(pages[index]) }
        }, slides: !PanelPageMotion.shared.wasSwipeTurn)
        .fixedSize()
        // Liquid Glass's clear glass in Light Mode: the bar a little lighter where its selection is
        // not (`IslandGlassStyle.barLift`), white under the system's glass. Kept, clear, elsewhere.
        .background {
            let lifted = glassStyle.appearsLight(isDark: SystemAppearance.shared.glassIsDark) && !onNotchBand
                && SystemAppearance.shared.glassTint < IslandGlassStyle.frostedFrom
            Capsule().fill(.white.opacity(lifted ? IslandGlassStyle.barLift : 0))
                .glassEffect(lifted ? .clear.tint(.white.opacity(IslandGlassStyle.barFrost)) : .identity, in: .capsule)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
            // Written only when it changes: every reader lays out again.
            if Self.widths.values[key] != width { Self.widths.values[key] = width }
        }
    }
}
