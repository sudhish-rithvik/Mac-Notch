import CoreGraphics

/// The widgets of a page, each on whole cells of the board's grid (`FixedIslandLayout`).
nonisolated struct WidgetBoard: Sendable, Equatable {
    var widgets: [IslandWidget]
    var grid = BoardGrid.standard
}
