import SwiftUI

/// One widget on its background, laid out for exactly `size`.
struct IslandWidgetView: View {
    let widget: IslandWidget
    let size: CGSize

    @Environment(\.controlSize) private var controlSize
    @Environment(\.widgetBoard) private var board

    var body: some View {
        let corners = Self.outerCorners(widget.frame, size: size, board: board), room = WidgetRoom(outer: size, corners: corners)
        content(room)
            .frame(width: room.width, height: room.height)
            .controlSize(room.isRow ? .small : Metrics.Control.smaller(controlSize))
            // (Listen Again's button is as neutral as the plate.)
            .tint(widget.kind == .nowPlaying ? Color(white: 0.42) : nil)
            .padding(room.padding)
            .frame(width: size.width, height: size.height)
            .background { WidgetSurface(corners: corners) }
    }

    /// The corners of what is on `cells` of the board, concentric with the panel in its bottom corners.
    static func outerCorners(_ cells: GridRect, size: CGSize, board: WidgetBoardShape?) -> RectangleCornerRadii {
        ConcentricGeometry.outer(for: cells, grid: board?.grid ?? .standard, size: size, boardCorner: board?.cornerRadius ?? WidgetMetrics.cornerRadius)
    }

    @ViewBuilder private func content(_ room: WidgetRoom) -> some View {
        switch widget.kind {
        case .nowPlaying: NowPlayingWidget(widget: widget, room: room)
        case .timer: TimerWidget(widget: widget, room: room)
        case .stopwatch: StopwatchWidget(widget: widget, room: room)
        case .systemStats: SystemStatsWidget(widget: widget, room: room)
        case .battery: BatteryWidget(widget: widget, room: room)
        case .batteryHealth, .batteryPower: BatteryFigureWidget(widget: widget, room: room)
        case .diskSpace: DiskSpaceWidget(widget: widget, room: room)
        case .memory: MemoryWidget(widget: widget, room: room)
        case .chipTemperature: ChipTemperatureWidget(widget: widget, room: room)
        }
    }
}
