import Foundation

/// The app's fixed layout. Change these boards in code to change the island.
/// No saved widget board or editor is needed to display them.
nonisolated enum FixedIslandLayout {
    static let panel = PanelSettings()
    static let header: HeaderLayout = {
        // The legacy editor's initializer supplies a required Settings item.
        // The fixed header intentionally has neither Settings nor Siri.
        var header = HeaderLayout(leading: [.pages], trailing: [.pin])
        header.trailing = [.pin]
        return header
    }()

    private static func widget(_ kind: IslandWidgetKind, _ column: Int, _ row: Int,
                               _ width: Int, _ height: Int, options: Set<ElementID>? = nil) -> IslandWidget {
        IslandWidget(kind: kind, frame: GridRect(column: column, row: row, width: width, height: height),
                     options: options ?? kind.defaultOptions)
    }

    // Music on three quarters, Voice to Text (`VoiceTile`, no widget of the board's) on the last.
    static let voice = GridRect(column: 9, row: 0, width: 3, height: 3)
    static let home = WidgetBoard(widgets: [
        widget(.nowPlaying, 0, 0, 9, 3),
    ], grid: panel.grid)

    static let timer = WidgetBoard(widgets: [
        widget(.timer, 0, 0, 12, 2),
        widget(.stopwatch, 0, 2, 12, 1),
    ], grid: panel.grid)

    // One calendar over the whole page (`CalendarTile`, no widget of the board's).
    static let wholePage = GridRect(column: 0, row: 0, width: 12, height: 3)
    static let calendar = WidgetBoard(widgets: [], grid: panel.grid)

    // No history graph: CPU, GPU and memory are sampled only while this page is visible.
    static let stats = WidgetBoard(widgets: [
        widget(.systemStats, 0, 0, 6, 3, options: [.cpuLoad, .gpuLoad, .memoryLoad, .statsDials]),
        widget(.battery, 6, 0, 3, 1),
        widget(.batteryPower, 9, 0, 3, 1),
        widget(.batteryHealth, 6, 1, 3, 1),
        widget(.chipTemperature, 9, 1, 3, 1),
        widget(.memory, 6, 2, 3, 1),
        widget(.diskSpace, 9, 2, 3, 1),
    ], grid: panel.grid)

    static func board(for page: ExpandedPage) -> WidgetBoard {
        switch page {
        case .timer: timer
        case .battery: stats
        case .calendar: calendar
        default: home
        }
    }
}
