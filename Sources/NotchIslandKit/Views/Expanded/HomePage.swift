import SwiftUI

/// A page of widgets: home's board, the timer's, the battery's or one the user added (`WidgetPages`),
/// arranged in Settings ▸ Widgets.
struct HomePage: View {
    var page: ExpandedPage = .home

    @Environment(AppModel.self) private var model

    var body: some View {
        // (Photographed for Settings: a board of the picture's own, nothing of the user's.)
        WidgetBoardView(board: model.isPictureScene ? (model.lyrics.isDemo ? .picturedLyrics : .pictured) : model.boards.store(for: page).board, page: page)
            .overlay {
                if !model.isPictureScene {
                    switch page {
                    case .home: tile(VoiceTile.widget) { VoiceTile(size: $0, corners: $1) }
                    case .calendar: tile(CalendarTile.widget) { CalendarTile(size: $0, corners: $1) }
                    default: EmptyView()
                    }
                }
            }
    }

    /// A view of the page's own on its cells of the board, as the widgets are on theirs (`WidgetBoardView`).
    private func tile(_ widget: IslandWidget, @ViewBuilder _ view: @escaping (CGSize, RectangleCornerRadii) -> some View) -> some View {
        let layout = model.layout(for: page), grid = FixedIslandLayout.panel.grid
        return GeometryReader { proxy in
            let frame = WidgetBoardGeometry(size: proxy.size, grid: grid).frame(for: widget.frame)
            view(frame.size, IslandWidgetView.outerCorners(
                widget, size: frame.size, board: WidgetBoardShape(grid: grid, cornerRadius: ConcentricGeometry.boardCornerRadius(layout))))
                .offset(x: frame.minX, y: frame.minY)
        }
        .padding(layout.boardInset)
    }
}
