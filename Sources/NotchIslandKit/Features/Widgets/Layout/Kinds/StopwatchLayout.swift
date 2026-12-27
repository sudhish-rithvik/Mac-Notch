import SwiftUI

/// The stopwatch on one row: Start at its leading end and Reset at its trailing one, the time large between them.
nonisolated enum StopwatchLayout {
    static func layout(_ widget: IslandWidget, _ room: WidgetRoom) -> WidgetLayout {
        let parts = TimeAndButtons(widget: widget, room: room, time: .readout, widest: "00:00")
        return WidgetLayout(slots: parts.between(.stopwatchButton, .resetButton))
    }
}
