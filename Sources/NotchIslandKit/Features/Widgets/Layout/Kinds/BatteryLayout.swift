import SwiftUI

/// The battery on one row: the battery itself with the percentage cut out of it, and the time left a figure at the other end.
nonisolated enum BatteryLayout {
    /// The battery's width at a height (`BatteryGlyph`: its body, a gap and the terminal).
    static func glyphWidth(_ height: CGFloat) -> CGFloat { height * 2.42 }

    /// How wide "3h 12m" is to its size, its units small.
    private static let timeShare: CGFloat = 2.95
    /// Between the battery and the time beside it.
    private static let gap: CGFloat = 9

    /// The time is as large as a readout's value there (`ReadingLayout`).
    static func layout(_ widget: IslandWidget, _ room: WidgetRoom) -> WidgetLayout {
        let margin = room.textMargin, width = room.width - 2 * margin, outer = room.outer
        let height = min(outer.height * 0.66, (width - gap - outer.height * 1.32) / 2.42).rounded(.down)
        let x = margin + glyphWidth(height) + gap, rest = room.width - margin - x
        let figure = (outer.height * min(max(0.41 + outer.width / outer.height * 0.04, 0.54), 0.69) * 2).rounded() / 2
        var time = TextSlot.value(min(figure, LayoutKit.points(rest, 1 / timeShare, 12...32)), alignment: .trailing)
        time.hasSmallUnits = true
        return WidgetLayout(slots: [
            .drawing(.batteryGlyph, CGRect(x: margin, y: (room.height - height) / 2, width: glyphWidth(height), height: height)),
            .text(.timeRemaining, CGRect(x: x, y: 0, width: rest, height: room.height), time),
        ])
    }

    /// A word in that figure's place ("Charging"): a name's size beside it, no headline.
    static func word(_ slot: TextSlot) -> TextSlot {
        var word = slot
        word.size = max((slot.size * 1.4).rounded() / 2, slot.least)
        return word
    }
}
