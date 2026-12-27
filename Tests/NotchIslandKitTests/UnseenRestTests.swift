import AppKit
import Testing
@testable import NotchIslandKit

/// What moves on a page of the panel rests while the panel is hidden (`LyricsList`).
@MainActor struct UnseenRestTests {
    @Test func aHiddenPanelsPageIsStillOnlyAfterTheClose() async throws {
        let rest = UnseenRest()
        rest.follow(hidden: false) {}
        #expect(!rest.isResting)
        var changes = 0
        rest.follow(hidden: true) { changes += 1 }
        // Still seen while the panel closes.
        #expect(!rest.isResting && changes == 0)
        // (The whole suite keeps the main thread for long.)
        let end = ContinuousClock.now + .seconds(90)
        while changes == 0, ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(50)) }
        #expect(rest.isResting && changes == 1)
        // Shown again: at once.
        rest.follow(hidden: false) { changes += 1 }
        #expect(!rest.isResting && changes == 1)
    }

    @Test func openedAgainBeforeItWasGoneItGoesOn() async throws {
        let rest = UnseenRest()
        rest.follow(hidden: false) {}
        rest.follow(hidden: true) { Issue.record("went off though shown") }
        rest.follow(hidden: false) {}
        try await Task.sleep(for: .seconds(UnseenRest.after + 0.3))
        #expect(!rest.isResting)
    }

    @Test func madeInAHiddenPanelItNeverStarts() {
        let rest = UnseenRest()
        rest.follow(hidden: true) {}
        #expect(rest.isResting)
    }
}
