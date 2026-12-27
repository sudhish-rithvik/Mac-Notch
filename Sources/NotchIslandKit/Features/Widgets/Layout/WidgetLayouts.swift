import SwiftUI

/// Every kind's layout, by kind: the one place a widget's parts get their slots from (`WidgetLayout`).
nonisolated enum WidgetLayouts {
    static func layout(_ widget: IslandWidget, _ room: WidgetRoom) -> WidgetLayout {
        letters(widget, room).boxed(in: room)
    }

    /// Its texts where their letters stand, those without a box of their kind's own.
    private static func letters(_ widget: IslandWidget, _ room: WidgetRoom) -> WidgetLayout {
        switch widget.kind {
        case .nowPlaying: NowPlayingLayout.layout(widget, room)
        case .timer: TimerLayout.layout(widget, room)
        case .stopwatch: StopwatchLayout.layout(widget, room)
        case .battery: BatteryLayout.layout(widget, room)
        case .systemStats: SystemStatsLayout.layout(widget, room)
        case .batteryHealth, .batteryPower, .diskSpace, .memory, .chipTemperature: ReadingLayout.layout(widget, room)
        }
    }
}
