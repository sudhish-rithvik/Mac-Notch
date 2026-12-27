import SwiftUI

/// A time and the buttons that start, stop and clear it, as the timer and the stopwatch both have them: the time at the
/// buttons' end or between them.
nonisolated struct TimeAndButtons {
    let widget: IslandWidget
    let room: WidgetRoom
    let time: ElementID
    /// The widest it comes to read: it keeps its size as it runs.
    let widest: String

    /// The buttons in a corner of a taller widget, by the room left for them.
    private static let sides: ClosedRange<CGFloat> = 24...44
    /// Between a button and the time beside it, at least, and between two buttons where the time needs the room.
    private static let gap: CGFloat = 5
    /// The least a capsule is wider than tall: it is still seen to be one.
    private static let leastCapsule: CGFloat = 1.25

    // MARK: The time at the buttons' end

    /// Under something as tall as `top`, in the widget's bottom corners, each as far in from the side as from the bottom.
    /// Where the time would be small beside the buttons, they get smaller first. A button with nothing to do now is left
    /// out, its place kept: nothing moves as it comes.
    func atEnds(_ buttons: [ElementID], under top: CGFloat) -> [WidgetSlot] {
        let space = room.height - top, size = LayoutKit.points(space, 0.84, 18...52)
        let most = min(min(max(space * 0.86, Self.sides.lowerBound), Self.sides.upperBound), room.width * 0.22).rounded(), least = max(most * 0.7, 26)
        func line(_ side: CGFloat, gap: CGFloat = LayoutKit.buttonGap) -> (slots: [WidgetSlot], end: CGFloat) {
            let inset = self.inset(side)
            var slots: [WidgetSlot] = [], x = inset, end = inset
            for button in buttons {
                if !room.hidden.contains(button) {
                    slots.append(.button(button, CGRect(x: x, y: room.height - inset - side, width: side, height: side), ButtonSlot(anchor: .bottomLeading)))
                }
                end = x + room.buttonWidth(widget, button, side: side).rounded()
                x = end + gap
            }
            return (slots, end)
        }
        var side = most, row = line(side)
        func left() -> CGFloat { max(room.width - self.inset(side) - row.end - Self.gap, 1) }
        // Its figures about as tall as the buttons beside them.
        while side > least, width(min(size, side * 0.9)) > left() {
            side -= 1
            row = line(side)
        }
        if width(min(size, side * 0.9)) > left() { row = line(side, gap: Self.gap) }
        let inset = self.inset(side), left = left()
        let frame = CGRect(x: room.width - inset - left, y: room.height - inset - side, width: left, height: side)
        // About as tall as the buttons it stands on their own bottom; clearly smaller, it would seem to have slipped down.
        let isLow = size * min(left / width(size), 1) * LayoutKit.capHeight > side * 0.62
        return row.slots + [slot(frame, size, alignment: .trailing, vertical: isLow ? .bottom : .center)]
    }

    /// How far in buttons in a taller widget's bottom corners stand, `side` tall: as the rounder of the two asks.
    private func inset(_ side: CGFloat) -> CGFloat {
        max(room.inset(.bottomLeading, part: side), room.inset(.bottomTrailing, part: side), LayoutKit.closest - room.padding, 0)
    }

    // MARK: The time between the buttons

    /// On one row: `first` at the leading end and `last` at the trailing one, the time large in the widget's own middle. Where
    /// there is less room the capsules are less wide.
    func between(_ first: ElementID, _ last: ElementID) -> [WidgetSlot] {
        let button = room.rowButton(), side = button.height, size = LayoutKit.points(room.height, 0.84, 18...52)
        var capsule = WidgetPlacement.capsuleRatio, ending: CGFloat = 0, middle: CGFloat = 1
        while true {
            ending = room.buttonWidth(widget, last, side: side, capsule: capsule)
            middle = max(room.width - 2 * (button.minX + max(room.buttonWidth(widget, first, side: side, capsule: capsule), ending) + Self.gap), 1)
            guard middle < width(size), capsule > Self.leastCapsule else { break }
            capsule -= 0.05
        }
        let end = CGRect(x: room.width - button.minX - ending, y: button.minY, width: side, height: side)
        var slots = [WidgetSlot.button(first, button, ButtonSlot(anchor: .leading, capsule: capsule))]
        if !room.hidden.contains(last) { slots.append(.button(last, end, ButtonSlot(anchor: .leading, capsule: capsule))) }
        return slots + [slot(CGRect(x: (room.width - middle) / 2, y: 0, width: middle, height: room.height), size, alignment: .center)]
    }

    // MARK: Its parts

    private func slot(_ frame: CGRect, _ size: CGFloat, alignment: TextStyle.Alignment, vertical: TextStyle.VerticalAlignment = .center) -> WidgetSlot {
        .text(time, frame, .value(size, alignment: alignment, vertical: vertical, weight: .regular, tone: .accent, widest: widest))
    }

    /// How wide the time is at its widest, `points` large.
    private func width(_ points: CGFloat) -> CGFloat { TextMeasure.width(widest, size: points, weight: .regular, isFigure: true) }
}
