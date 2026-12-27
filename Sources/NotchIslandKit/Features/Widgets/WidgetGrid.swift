import CoreGraphics

// A widget sits on whole cells of the board's grid, so every edge lines up with some other edge or with the
// island's centre. The board is centred under the notch.

nonisolated struct GridSize: Sendable, Hashable {
    var width: Int
    var height: Int
}

/// Whole cells: column and row of the top-left cell, and the size in cells.
nonisolated struct GridRect: Sendable, Hashable {
    var column: Int
    var row: Int
    var width: Int
    var height: Int

    var size: GridSize { GridSize(width: width, height: height) }
    var maxColumn: Int { column + width }
    var maxRow: Int { row + height }
}

/// The board's cells: how many, and the space between them.
nonisolated struct BoardGrid: Sendable, Hashable {
    /// Twelve columns by three rows gives near-square cells on the standard island, each row tall
    /// enough for one row of controls.
    static let standard = BoardGrid(columns: 12, rows: 3, gap: 8)

    let columns: Int
    let rows: Int
    /// Between two widgets, and the rhythm of the whole board.
    let gap: CGFloat
}

/// Points ↔ cells for a board drawn in `size`.
nonisolated struct WidgetBoardGeometry: Sendable, Equatable {
    let size: CGSize
    let grid: BoardGrid

    var gap: CGFloat { grid.gap }
    var cellWidth: CGFloat { (size.width - gap * CGFloat(grid.columns - 1)) / CGFloat(grid.columns) }
    var cellHeight: CGFloat { (size.height - gap * CGFloat(grid.rows - 1)) / CGFloat(grid.rows) }

    func frame(for rect: GridRect) -> CGRect {
        CGRect(
            x: CGFloat(rect.column) * (cellWidth + gap),
            y: CGFloat(rect.row) * (cellHeight + gap),
            width: CGFloat(rect.width) * cellWidth + CGFloat(rect.width - 1) * gap,
            height: CGFloat(rect.height) * cellHeight + CGFloat(rect.height - 1) * gap
        )
    }
}
