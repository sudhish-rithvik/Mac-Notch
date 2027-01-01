import Foundation

/// The app's fixed layout. Change these boards in code to change the island.
nonisolated enum FixedIslandLayout {
    /// The panel's size: how large its cells are and how many.
    static let panel = PanelLayout()

    private static func widget(_ kind: IslandWidgetKind, _ column: Int, _ row: Int, _ width: Int, _ height: Int,
                               _ options: Set<ElementID>) -> IslandWidget {
        IslandWidget(kind: kind, frame: GridRect(column: column, row: row, width: width, height: height), options: options)
    }

    private static let words: Set<ElementID> = [.label, .symbol]

    // Music on three quarters, Voice to Text (`VoiceTile`, no widget of the board's) on the last.
    static let voice = GridRect(column: 9, row: 0, width: 3, height: 3)
    static let home = WidgetBoard(widgets: [
        widget(.nowPlaying, 0, 0, 9, 3, [.artwork, .trackInfo, .artist, .progress, .playbackButtons, .skipButtons]),
    ])

    static let timer = WidgetBoard(widgets: [
        widget(.timer, 0, 0, 12, 2, [.ruler, .rulerUnit, .readout]),
        widget(.stopwatch, 0, 2, 12, 1, [.readout, .resetButton]),
    ])

    // One calendar over the whole page (`CalendarTile`, no widget of the board's).
    static let wholePage = GridRect(column: 0, row: 0, width: 12, height: 3)
    static let calendar = WidgetBoard(widgets: [])

    // The keyboard's switch and the trackpad's, half the page each (`KeyboardTile`, `TrackpadTile`).
    static let keyboard = GridRect(column: 0, row: 0, width: 6, height: 3)
    static let trackpad = GridRect(column: 6, row: 0, width: 6, height: 3)
    static let input = WidgetBoard(widgets: [])

    // CPU, GPU and memory are sampled only while this page is visible.
    static let stats = WidgetBoard(widgets: [
        widget(.systemStats, 0, 0, 6, 3, [.cpuLoad, .gpuLoad, .memoryLoad]),
        widget(.battery, 6, 0, 3, 1, [.batteryGlyph, .percentage, .timeRemaining]),
        widget(.batteryPower, 9, 0, 3, 1, words),
        widget(.batteryHealth, 6, 1, 3, 1, words),
        widget(.chipTemperature, 9, 1, 3, 1, words),
        widget(.memory, 6, 2, 3, 1, words),
        widget(.diskSpace, 9, 2, 3, 1, words),
    ])

    static func board(for page: ExpandedPage) -> WidgetBoard {
        switch page {
        case .timer: timer
        case .battery: stats
        case .calendar: calendar
        case .input: input
        default: home
        }
    }
}

/// The panel's board as `IslandLayout` sizes it: square cells, in points at the standard scale. The panel is exactly as
/// large as they make it, times the island's own scale (`IslandScale`).
nonisolated struct PanelLayout: Sendable, Equatable {
    var cell: CGFloat = 40
    var gap = BoardGrid.standard.gap
    var columns = BoardGrid.standard.columns
    var rows = BoardGrid.standard.rows
}
