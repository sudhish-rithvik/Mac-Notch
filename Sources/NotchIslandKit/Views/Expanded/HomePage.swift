import SwiftUI

/// A page of widgets: home's board, the timer's, the battery's or the calendar's (`FixedIslandLayout`).
struct HomePage: View {
    var page: ExpandedPage = .home

    @Environment(AppModel.self) private var model

    var body: some View {
        WidgetBoardView(board: FixedIslandLayout.board(for: page), page: page)
            .overlay {
                switch page {
                case .home: tile(FixedIslandLayout.voice) { VoiceTile(size: $0, corners: $1) }
                case .calendar: tile(FixedIslandLayout.wholePage) { CalendarTile(size: $0, corners: $1) }
                case .input:
                    tile(FixedIslandLayout.keyboard) { KeyboardTile(size: $0, corners: $1) }
                    tile(FixedIslandLayout.trackpad) { TrackpadTile(size: $0, corners: $1) }
                default: EmptyView()
                }
            }
    }

    /// A view of the page's own on its cells of the board, as the widgets are on theirs (`WidgetBoardView`).
    private func tile(_ cells: GridRect, @ViewBuilder _ view: @escaping (CGSize, RectangleCornerRadii) -> some View) -> some View {
        let layout = model.layout(for: page), grid = BoardGrid.standard
        return GeometryReader { proxy in
            let frame = WidgetBoardGeometry(size: proxy.size, grid: grid).frame(for: cells)
            view(frame.size, IslandWidgetView.outerCorners(
                cells, size: frame.size, board: WidgetBoardShape(grid: grid, cornerRadius: ConcentricGeometry.boardCornerRadius(layout))))
                .offset(x: frame.minX, y: frame.minY)
        }
        .padding(layout.boardInset)
    }
}
