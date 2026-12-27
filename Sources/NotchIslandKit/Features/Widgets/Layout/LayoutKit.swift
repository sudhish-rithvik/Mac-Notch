import SwiftUI

/// The measures and the few arrangements every widget is built from, so all of them share one look:
/// the same margins, the same sizes of type for the same kind of text, buttons and symbols in the
/// same places, and every part in a corner as far from the side as from the top or bottom.
nonisolated enum LayoutKit {
    /// Letters stand this far from the widget's edge: a line of text as near it as a round button
    /// looked nearer, and one in a corner ran into its curve.
    static let textInset: CGFloat = 11
    /// Between a button or a symbol and the text beside it.
    static let gap: CGFloat = 8
    /// Between two buttons in a row.
    static let buttonGap: CGFloat = 6
    /// Between a header and what is under it.
    static let sectionGap: CGFloat = 8
    /// A capital's height, as a share of the type size (San Francisco's; the rounded figures' too).
    static let capHeight: CGFloat = 0.705
    /// From one line of a text to the next, as a share of the type size: as close as an accent over a capital
    /// and what hangs under the line before allow. The system's own (1.19) left a title of two lines as far
    /// apart as two texts.
    static let linePitch: CGFloat = 1.12
    /// The least room a text is given; a part of a text narrower is left out.
    static let leastTextWidth: CGFloat = 22
    /// A round part in a corner is never nearer the widget's edge than this.
    static let closest: CGFloat = 7

    /// The height a text of `size` stands in: its capitals', on one line.
    static func band(_ size: CGFloat, lines: Int = 1) -> CGFloat {
        size * capHeight + CGFloat(max(lines, 1) - 1) * size * linePitch
    }

    /// A size of type that grows with the room, within limits.
    static func points(_ room: CGFloat, _ ratio: CGFloat, _ range: ClosedRange<CGFloat>) -> CGFloat {
        (min(max(room * ratio, range.lowerBound), range.upperBound) * 2).rounded() / 2
    }
}

nonisolated extension WidgetRoom {
    /// One row of a board: everything on one line.
    var isRow: Bool { height < WidgetMetrics.singleRowHeight }

    /// How much further in than the padding letters start: nothing to keep off without a background.
    var textMargin: CGFloat { padding <= 2 ? 2 : max(0, LayoutKit.textInset - padding) }

    /// Where letters start and end: the inside less the margin letters keep.
    var letters: CGRect {
        let across = textMargin, down = isRow ? 2 : textMargin
        return CGRect(x: across, y: down, width: max(0, width - 2 * across), height: max(0, height - 2 * down))
    }

    nonisolated enum Corner { case topLeading, topTrailing, bottomLeading, bottomTrailing }

    func radius(_ corner: Corner) -> CGFloat {
        switch corner {
        case .topLeading: corners.topLeading
        case .topTrailing: corners.topTrailing
        case .bottomLeading: corners.bottomLeading
        case .bottomTrailing: corners.bottomTrailing
        }
    }

    /// How far a round part `height` tall stands from the inside's side and from its top or bottom, in
    /// one of its corners: the same from both, concentric with the widget's corner where it is small
    /// enough to be (`ConcentricGeometry.cornerInset`).
    func inset(_ corner: Corner, part height: CGFloat) -> CGFloat {
        ConcentricGeometry.cornerInset(radius: radius(corner), part: height, padding: padding, closest: LayoutKit.closest)
    }

    /// How far letters in a corner stand from the inside's bottom (or top): further where the corner is
    /// rounder than a widget's own. Without a background there is no corner to keep off.
    func letterInset(_ corner: Corner) -> CGFloat {
        padding <= 2 ? textMargin : max(textMargin, (radius(corner) * 0.46 - padding).rounded())
    }

    /// From the inside's side to a round part on one row: as far from the widget's side as from its top
    /// and bottom.
    var rowInset: CGFloat { max(0, ((outer.height - rowSide) / 2 - padding).rounded()) }

    private var rowSide: CGFloat { min(outer.height - 12, 44).rounded() }

    /// A round button at the start of a row: as far from the widget's side as from its top and bottom,
    /// in the curve of its corner.
    func rowButton() -> CGRect {
        CGRect(x: rowInset, y: (height - rowSide) / 2, width: rowSide, height: rowSide)
    }

    /// How wide a button is where its room is `side` tall, in the look it has: what is beside it makes way for it.
    /// `capsule`: a capsule's width to its height.
    func buttonWidth(_ widget: IslandWidget, _ id: ElementID, side: CGFloat, capsule: CGFloat = WidgetPlacement.capsuleRatio) -> CGFloat {
        let look = widget.buttonLook(of: id)
        guard look.hasShape else { return side }
        return side * look.size * (look.isCapsule ? capsule : 1)
    }
}
