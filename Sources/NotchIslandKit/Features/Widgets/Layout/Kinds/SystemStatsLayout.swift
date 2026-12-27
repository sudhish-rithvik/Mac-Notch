import CoreGraphics

/// The system's loads: a dial for each, side by side.
nonisolated enum SystemStatsLayout {
    /// In the order they are drawn.
    static let loads: [ElementID] = [.cpuLoad, .gpuLoad, .memoryLoad]

    static func layout(_ widget: IslandWidget, _ room: WidgetRoom) -> WidgetLayout {
        let shown = loads.filter(widget.shows)
        return WidgetLayout(slots: zip(shown, DialRow.dials(shown.count, in: room)).map { .drawing($0, $1) })
    }
}
