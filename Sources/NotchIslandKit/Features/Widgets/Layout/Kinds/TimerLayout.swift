import SwiftUI

/// The timer: its ruler over a row in the widget's bottom corners — the buttons down to the leading one, the time down
/// to the trailing one, each as far from the side as from the bottom, whatever its width.
nonisolated enum TimerLayout {
    /// The ruler's room over the row: its ticks and the marker under them.
    static let rulerHeight: CGFloat = 36

    static func layout(_ widget: IslandWidget, _ room: WidgetRoom) -> WidgetLayout {
        let parts = TimeAndButtons(widget: widget, room: room, time: .readout, widest: "00:00")
        // (Cancel's place is kept while no timer runs: the time keeps its size as one starts.)
        return WidgetLayout(slots: [.drawing(.ruler, CGRect(x: 0, y: 0, width: room.width, height: rulerHeight))]
            + parts.atEnds([.timerActions, .timerCancel], under: rulerHeight + 4))
    }
}
