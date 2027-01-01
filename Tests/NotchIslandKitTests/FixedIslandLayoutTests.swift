import AppKit
import SwiftUI
import Testing
@testable import NotchIslandKit

/// The app's fixed pages: every widget on its cells, none over another, and each of them drawn.
@MainActor @Suite struct FixedIslandLayoutTests {
    nonisolated private static let pages: [ExpandedPage] = [.home, .timer, .battery, .calendar, .input]

    @Test func musicHasThreeQuartersAndVoiceTheRest() {
        let board = FixedIslandLayout.home, voice = FixedIslandLayout.voice
        #expect(board.widgets.map(\.kind) == [.nowPlaying])
        #expect(board.widgets[0].frame == GridRect(column: 0, row: 0, width: 9, height: 3))
        #expect(voice == GridRect(column: 9, row: 0, width: 3, height: 3))
    }

    @Test(arguments: pages) func everyCellIsTakenOnce(_ page: ExpandedPage) {
        var cells = FixedIslandLayout.board(for: page).widgets.map(\.frame)
        if page == .home { cells.append(FixedIslandLayout.voice) }
        if page == .calendar { cells.append(FixedIslandLayout.wholePage) }
        if page == .input { cells += [FixedIslandLayout.keyboard, FixedIslandLayout.trackpad] }
        let grid = BoardGrid.standard
        var taken = Array(repeating: 0, count: grid.columns * grid.rows)
        for rect in cells {
            #expect(rect.column >= 0 && rect.row >= 0 && rect.maxColumn <= grid.columns && rect.maxRow <= grid.rows)
            for row in rect.row..<rect.maxRow { for column in rect.column..<rect.maxColumn { taken[row * grid.columns + column] += 1 } }
        }
        #expect(taken.allSatisfy { $0 == 1 })
    }

    /// Laid out and drawn at the design's size and at the smallest island's: something is on each page.
    @Test(arguments: pages) func everyPageIsDrawn(_ page: ExpandedPage) throws {
        let model = AppModel()
        for scale in [1, 0.8] {
            let size = CGSize(width: 600 * scale, height: 160 * scale)
            let host = NSHostingView(rootView: HomePage(page: page).frame(width: size.width, height: size.height)
                .background(.black).environment(model).environment(\.colorScheme, .dark))
            host.frame = CGRect(origin: .zero, size: size)
            host.layoutSubtreeIfNeeded()
            let picture = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: picture)
            var bright = 0
            for x in stride(from: 0, to: picture.pixelsWide, by: 3) {
                for y in stride(from: 0, to: picture.pixelsHigh, by: 3) where (picture.colorAt(x: x, y: y)?.brightnessComponent ?? 0) > 0.4 { bright += 1 }
            }
            #expect(bright > 20, "\(page) at \(scale)")
        }
    }
}
