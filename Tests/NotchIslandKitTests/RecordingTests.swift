import Foundation
import ScreenCaptureKit
import Testing
@testable import NotchIslandKit

@Suite struct ScreenRecordingTests {
    @Test func commands() {
        #expect(AppCommand.parse(URL(string: "notchisland://record")!) == .toggleRecording)
        #expect(AppCommand.parse(URL(string: "notchisland://demo/recording")!) == .demo(.recording(true)))
        #expect(AppCommand.parse(URL(string: "notchisland://demo/recording?on=0")!) == .demo(.recording(false)))
    }

    /// Named as macOS names a recording, where the Screenshot app saves.
    @Test func movieIsNamedAsMacOSNamesOne() {
        var parts = DateComponents()
        (parts.year, parts.month, parts.day, parts.hour, parts.minute, parts.second) = (2026, 10, 8, 21, 58, 3)
        let date = Calendar.current.date(from: parts)!
        let url = ScreenRecorder.newMovieURL(now: date)
        #expect(url.lastPathComponent == "Screen Recording 2026-10-08 at 21.58.03.mov")
        #expect(url.deletingLastPathComponent() == ScreenRecorder.saveDirectory())
    }

    /// A movie that cannot be written (the disk full) is told: the helper ends, and the island's red goes.
    @Test @MainActor func aFailedMovieIsTold() async throws {
        var told: [String] = []
        let watch = RecordingWatch(stopped: { told.append("stopped") }, finished: { told.append("finished") }, failed: { told.append($0) })
        let configuration = SCRecordingOutputConfiguration()
        configuration.outputURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mov")
        let output = SCRecordingOutput(configuration: configuration, delegate: watch)
        let full = NSError(domain: NSCocoaErrorDomain, code: NSFileWriteOutOfSpaceError)
        watch.recordingOutput(output, didFailWithError: full)
        for _ in 0..<100 where told.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(told == [full.localizedDescription])
    }

}

@Suite struct MemoryReadoutTests {
}

@Suite struct RecordingThumbnailTests {
    /// Save to … moves the movie, under its own name or "… 2" beside one of that name; where it is,
    /// it stays.
    @Test @MainActor func savingMovesItUnderAFreeName() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("thumbnail-\(UUID().uuidString)")
        let from = root.appendingPathComponent("from"), to = root.appendingPathComponent("to")
        try FileManager.default.createDirectory(at: from, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: to, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let movie = from.appendingPathComponent("Screen Recording.mov")
        try Data([1]).write(to: movie)
        try Data([2]).write(to: to.appendingPathComponent("Screen Recording.mov"))
        let moved = try #require(RecordingThumbnail.move(movie, to: to))
        #expect(moved.lastPathComponent == "Screen Recording 2.mov")
        #expect(!FileManager.default.fileExists(atPath: movie.path) && FileManager.default.fileExists(atPath: moved.path))
        #expect(RecordingThumbnail.move(moved, to: to) == moved)
    }
}

@Suite struct PageSwipeTests {

    /// A swipe turns one page in the picker's order, and stops at either end.
    @Test @MainActor func turnsOnePageAndStopsAtTheEnds() throws {
        let model = AppModel()
        let pages = ExpandedPage.allCases
        try #require(pages.count >= 2)
        model.island.page = pages[0]
        model.controller.turnPage(by: -1)
        #expect(model.island.page == pages[0])
        model.controller.turnPage(by: 1)
        #expect(model.island.page == pages[1])
        model.island.page = pages[pages.count - 1]
        model.controller.turnPage(by: 1)
        #expect(model.island.page == pages[pages.count - 1])
        model.controller.turnPage(by: -1)
        #expect(model.island.page == pages[pages.count - 2])
    }
}
