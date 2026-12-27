import SwiftUI

extension EnvironmentValues {
    @Entry var widgetBoard: WidgetBoardShape?
    /// The shelf page's Quick Look thumbnails.
    @Entry var shelfThumbnails: ThumbnailCache?
}

/// Where the widgets are drawn on the panel's board: its grid, and its bottom corners' radius
/// (`ConcentricGeometry.boardCornerRadius`), so a widget in a bottom corner is concentric with the panel.
nonisolated struct WidgetBoardShape: Equatable, Sendable {
    var grid: BoardGrid
    var cornerRadius: CGFloat
}

nonisolated extension RectangleCornerRadii {
    static func uniform(_ radius: CGFloat) -> RectangleCornerRadii {
        RectangleCornerRadii(topLeading: radius, bottomLeading: radius, bottomTrailing: radius, topTrailing: radius)
    }

    /// The one radius of all four corners, if they share one.
    var uniformRadius: CGFloat? {
        topLeading == bottomLeading && topLeading == bottomTrailing && topLeading == topTrailing ? topLeading : nil
    }
}
