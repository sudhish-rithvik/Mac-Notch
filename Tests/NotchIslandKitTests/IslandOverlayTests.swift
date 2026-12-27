import AppKit
import Testing
@testable import NotchIslandKit

/// What the island does with several things open or due at once, on a model of its own: no screen, so
/// no window, and nothing of the user's is written.
@MainActor @Suite("The island with several things at once")
struct IslandOverlayTests {
    private static func withModel(_ body: (AppModel, IslandController) async throws -> Void) async rethrows {
        let name = "ni2.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = Preferences(defaults: defaults)
        preferences.hapticsEnabled = false
        preferences.timerSound = false
        let model = AppModel(preferences: preferences)
        try await body(model, model.controller)
    }

    private static func wait(_ seconds: Double = 40, until condition: () -> Bool) async throws {
        let deadline = Date.now.addingTimeInterval(seconds)
        while !condition(), Date.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func aFinishedTimerComesBackAfterAnotherBanner() async throws {
        try await Self.withModel { model, controller in
            controller.start()
            // Again if other suites kept the main thread past the banner's own half a minute.
            for _ in 0..<5 {
                model.timers.start(duration: 0.02)
                try await Self.wait { model.island.presentation == .banner(.timerFinished) }
                model.banners.post(.power(.connected), duration: 0.05)
                try await Self.wait { model.banners.current != .power(.connected) }
                try await Self.wait { model.banners.current == .timerFinished || !model.timers.isCountdownActive }
                if model.banners.current == .timerFinished { break }
            }
            #expect(model.banners.current == .timerFinished)
            // Done: neither comes back.
            model.timers.acknowledge()
            model.banners.dismiss(.timerFinished)
            try await Task.sleep(for: .milliseconds(100))
            #expect(model.banners.current == nil)
            #expect(!model.timers.isCountdownActive)
        }
    }
}

@MainActor @Suite struct LiquidCardStateTests {
    private let card = LiquidBlob(rect: CGRect(x: 1200, y: 800, width: 300, height: 60), radius: 20)

    @Test func theCardCountsAsUpFromTheStart() {
        let state = LiquidCardState()
        #expect(!state.isShown && state.target == nil)
        state.prepare(towards: card)
        #expect(state.isShown)
        #expect(state.target == card)
        #expect(!state.isLeaving)
        // Called off before it left.
        state.stop()
        #expect(!state.isShown && state.target == nil)
    }

    @Test func theFirstMotionTakesOver() {
        let state = LiquidCardState()
        state.notch = CGRect(x: 660, y: 950, width: 190, height: 32)
        state.prepare(towards: card)
        let from = LiquidFlow.start(notch: state.notch, towards: card.rect)
        state.start(.out(start: .now, from: from, to: card))
        #expect(state.isShown && state.target == card)
        state.start(.back(start: .now, from: card))
        #expect(state.isLeaving && state.target == nil)
        // On its way already: nothing new is due.
        state.prepare(towards: card)
        #expect(state.target == nil)
        state.stop()
        #expect(!state.isShown)
    }
}
