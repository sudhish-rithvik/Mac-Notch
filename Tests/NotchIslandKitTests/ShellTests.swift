import AppKit
import Foundation
import Testing
@testable import NotchIslandKit

// MARK: - AppCommand.parse

@Suite("AppCommand.parse")
struct AppCommandParseTests {
    nonisolated static let valid: [(String, AppCommand)] = [
        ("notchisland://open", .open(nil)),
        ("notchisland://open?page=home", .open(.home)),
        ("notchisland://open?page=shelf", .open(.shelf)),
        ("notchisland://open?page=timer", .open(.timer)),
        ("notchisland://close", .close),
        ("notchisland://pin", .togglePin),
        ("notchisland://media/play", .media(.play)),
        ("notchisland://media/pause", .media(.pause)),
        ("notchisland://media/toggle", .media(.togglePlayPause)),
        ("notchisland://media/next", .media(.next)),
        ("notchisland://media/previous", .media(.previous)),
        ("notchisland://timer", .startTimer(minutes: AppCommand.defaultTimerMinutes)),
        ("notchisland://timer?minutes=25", .startTimer(minutes: 25)),
        ("notchisland://timer?minutes=0.5", .startTimer(minutes: 0.5)),
        ("notchisland://timer?minutes=1440", .startTimer(minutes: 1440)),
        ("notchisland://timer/cancel", .cancelTimer),
        ("notchisland://stopwatch", .startStopwatch),
        ("notchisland://demo/media", .demo(.media)),
        ("notchisland://demo/charging", .demo(.charging)),
        ("notchisland://demo/unplug", .demo(.unplug)),
        ("notchisland://demo/low", .demo(.low)),
        ("notchisland://demo/timerdone", .demo(.timerDone)),
        ("notchisland://demo/drop", .demo(.drop)),
        ("notchisland://demo/shelf", .demo(.shelf)),
        ("notchisland://demo/reset", .demo(.reset)),
        ("notchisland://demo/hover", .demo(.hover(true))),
        ("notchisland://demo/hover?inside=1", .demo(.hover(true))),
        ("notchisland://demo/hover?inside=0", .demo(.hover(false))),
        ("notchisland://demo/hover?inside=false", .demo(.hover(false))),
        // Case-insensitive scheme, route, parameter names and page values.
        ("NotchIsland://OPEN?Page=Shelf", .open(.shelf)),
        ("notchisland://Media/Next", .media(.next)),
        ("notchisland://demo/TimerDone", .demo(.timerDone)),
        // Without the authority slashes, and with a trailing slash.
        ("notchisland:media/next", .media(.next)),
        ("notchisland://open/", .open(nil)),
        // Unknown parameters are ignored; the first of a repeated parameter wins.
        ("notchisland://close?from=shortcut", .close),
        ("notchisland://timer?minutes=10&minutes=20", .startTimer(minutes: 10)),
    ]

    nonisolated static let invalid: [String] = [
        "https://open",
        "notchisland://",
        "notchisland://unknown",
        "notchisland://open?page=settings",
        "notchisland://open?page=",
        "notchisland://media",
        "notchisland://media/stop",
        "notchisland://media/next/extra",
        "notchisland://timer?minutes=0",
        "notchisland://timer?minutes=-5",
        "notchisland://timer?minutes=abc",
        "notchisland://timer?minutes=",
        "notchisland://timer?minutes=1441",
        "notchisland://timer?minutes=nan",
        "notchisland://timer?minutes=inf",
        "notchisland://timer/pause",
        "notchisland://demo",
        "notchisland://demo/party",
        "notchisland://demo/hover?inside=maybe",
    ]

    @Test(arguments: valid)
    func parsesValidRoute(_ string: String, _ expected: AppCommand) throws {
        let url = try #require(URL(string: string))
        #expect(AppCommand.parse(url) == expected)
    }

    @Test(arguments: invalid)
    func rejectsInvalidRoute(_ string: String) throws {
        let url = try #require(URL(string: string))
        #expect(AppCommand.parse(url) == nil)
    }
}

// MARK: - Preferences

@Suite("Preferences")
struct PreferencesTests {
    /// A throwaway defaults domain per test.
    private static func withDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
        let name = "ni2.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        try body(defaults)
    }

    @Test func sanitisesStoredValues() {
        Self.withDefaults { defaults in
            defaults.set(5.0, forKey: "ni2.hoverDelay")
            defaults.set("gigantic", forKey: "ni2.scale")
            defaults.set("yes", forKey: "ni2.openOnHover")
            var preferences = Preferences(defaults: defaults)
            #expect(preferences.hoverDelay == Preferences.hoverDelayRange.upperBound)
            #expect(preferences.scale == .compact)  // shown as "Standard"
            #expect(preferences.openOnHover)

            defaults.set(-1.0, forKey: "ni2.hoverDelay")
            preferences = Preferences(defaults: defaults)
            #expect(preferences.hoverDelay == Preferences.hoverDelayRange.lowerBound)

            defaults.set(Double.nan, forKey: "ni2.hoverDelay")
            preferences = Preferences(defaults: defaults)
            #expect(preferences.hoverDelay == Preferences.defaultHoverDelay)
        }
    }

    @Test func doesNotReadLegacyKeys() {
        Self.withDefaults { defaults in
            defaults.set(0.7, forKey: "dwellDelay")
            defaults.set(false, forKey: "haptics")
            let preferences = Preferences(defaults: defaults)
            #expect(preferences.hoverDelay == Preferences.defaultHoverDelay)
            #expect(preferences.hapticsEnabled)
        }
    }
}

// MARK: - Haptics

@Suite("Haptics")
struct HapticsTests {
    @Test func throttlesEachEventSeparately() {
        var throttle = HapticThrottle()
        func admit(_ event: Haptics.Event, at time: TimeInterval) -> Bool { throttle.admit(event, at: time) }
        #expect(admit(.open, at: 10.000))
        // A burst of volume ticks does not swallow the close pulse that lands inside it.
        #expect(admit(.tick, at: 10.290))
        #expect(admit(.close, at: 10.300))
        #expect(admit(.open, at: 10.600))
    }

    /// A question that opens the island: its alert and the opening were felt as two.
    @Test func oneMomentIsOnePulse() {
        var throttle = HapticThrottle()
        func admit(_ event: Haptics.Event, at time: TimeInterval) -> Bool { throttle.admit(event, at: time) }
        #expect(admit(.alert, at: 5))
        #expect(!admit(.open, at: 5.02))
        #expect(admit(.tick, at: 5.03) && admit(.step, at: 5.04))
        #expect(admit(.close, at: 5.26))
    }

    @Test func tickAllowsFortyMilliseconds() {
        var throttle = HapticThrottle()
        func admit(_ event: Haptics.Event, at time: TimeInterval) -> Bool { throttle.admit(event, at: time) }
        #expect(admit(.tick, at: 1.000))
        #expect(!admit(.tick, at: 1.039))
        #expect(admit(.tick, at: 1.040))
        #expect(!admit(.tick, at: 1.060))
        #expect(admit(.tick, at: 1.085))
    }

    @Test func rejectedPulsesDoNotExtendTheWindow() {
        var throttle = HapticThrottle()
        func admit(_ event: Haptics.Event, at time: TimeInterval) -> Bool { throttle.admit(event, at: time) }
        #expect(admit(.alert, at: 0))
        #expect(!admit(.alert, at: 0.2))
        #expect(admit(.alert, at: 0.25))
    }

    @Test func patterns() {
        #expect(Haptics.pattern(for: .open) == .alignment)
        #expect(Haptics.pattern(for: .close) == .alignment)
        #expect(Haptics.pattern(for: .snap) == .alignment)
        #expect(Haptics.pattern(for: .tick) == .levelChange)
        #expect(Haptics.pattern(for: .drop) == .levelChange)
        #expect(Haptics.pattern(for: .alert) == .generic)
    }
}

// MARK: - System activity

@Suite("SystemActivity")
struct SystemActivityTests {
    @Test func everyEdgePairTogglesSuspension() {
        let pairs: [(ActivitySignals.Edge, ActivitySignals.Edge)] = [
            (.screensDidSleep, .screensDidWake),
            (.sessionDidResignActive, .sessionDidBecomeActive),
            (.systemWillSleep, .systemDidWake),
            (.screenLocked, .screenUnlocked),
        ]
        for (down, up) in pairs {
            var signals = ActivitySignals()
            #expect(!signals.isSuspended)
            signals.apply(down)
            #expect(signals.isSuspended)
            signals.apply(up)
            #expect(!signals.isSuspended)
        }
    }

    @Test func darkWakeKeepsSuspendedWhileScreensSleep() {
        var signals = ActivitySignals()
        signals.apply(.screensDidSleep)
        signals.apply(.systemWillSleep)
        signals.apply(.systemDidWake)   // maintenance wake: screens stay dark
        #expect(signals.isSuspended)
        signals.apply(.screensDidWake)
        #expect(!signals.isSuspended)
    }

    @Test func unlockAfterWakeResumes() {
        var signals = ActivitySignals()
        signals.apply(.screenLocked)
        signals.apply(.screensDidSleep)
        signals.apply(.screensDidWake)
        #expect(signals.isSuspended)    // lock screen still up
        signals.apply(.screenUnlocked)
        #expect(!signals.isSuspended)
    }

    @Test func thermalConstraint() {
        #expect(!SystemActivity.isConstrained(.nominal))
        #expect(!SystemActivity.isConstrained(.fair))
        #expect(SystemActivity.isConstrained(.serious))
        #expect(SystemActivity.isConstrained(.critical))
    }
}

// MARK: - Feature plan

@Suite("FeatureState")
struct FeatureStateTests {
    private func state(nowPlaying: Bool = true, webMedia: Bool = true, trusted: Bool = true, shelf: Bool = true, suspended: Bool = false,
                       liquidAirPods: Bool = true, anchor: Bool = true) -> FeatureState {
        FeatureState(showNowPlaying: nowPlaying, showWebMedia: webMedia, accessibilityTrusted: trusted, shelfEnabled: shelf,
                     suspended: suspended, liquidAirPods: liquidAirPods, anchorEnabled: anchor)
    }

    @Test func unchangedStateDoesNothing() {
        #expect(FeatureState.actions(from: state(), to: state()).isEmpty)
    }

    @Test func firstApplicationStartsWhatIsOnAndStoppingEndsIt() {
        #expect(FeatureState.actions(from: nil, to: state())
                == [.startMedia, .setWebMedia(true), .startDragMonitor, .setFullscreenMonitor(true), .setAnchor(true)])
        #expect(FeatureState.actions(from: state(), to: .off)
                == [.stopMedia, .setWebMedia(false), .stopDragMonitor, .setFullscreenMonitor(false), .setAnchor(false)])
    }

    @Test func eachSwitchTouchesItsOwnFeatureOnly() {
        #expect(FeatureState.actions(from: state(), to: state(webMedia: false)) == [.setWebMedia(false)])
        #expect(FeatureState.actions(from: state(), to: state(shelf: false)) == [.stopDragMonitor])
        #expect(FeatureState.actions(from: state(trusted: false), to: state()) == [.setAnchor(true)])
    }

    @Test func aLiquidCardTurnedOnHasItsFramesWorkedOutAhead() {
        #expect(FeatureState.actions(from: state(liquidAirPods: false), to: state()) == [.prewarmLiquid])
        #expect(FeatureState.actions(from: state(), to: state(liquidAirPods: false)).isEmpty)
        #expect(!FeatureState.actions(from: nil, to: state()).contains(.prewarmLiquid))
    }
}

// MARK: - Menu and Settings copy

@Suite("Shell copy")
struct ShellCopyTests {
    private let english = Locale(identifier: "en_US")

    @Test func timerTitlesArePluralised() {
        #expect(MenuBarMenu.timerTitle(minutes: 1, locale: english) == "1 minute")
        #expect(MenuBarMenu.timerTitle(minutes: 5, locale: english) == "5 minutes")
        #expect(MenuBarMenu.timerTitle(minutes: 45, locale: english) == "45 minutes")
        #expect(MenuBarMenu.timerPresets == [1, 5, 10, 15, 25, 45])
    }

    @Test func menuSymbolsExist() {
        let symbols = [
            "capsule.tophalf.filled", "rectangle.topthird.inset.filled", "pin", "timer", "xmark.circle", "stopwatch",
            "music.note", "play.fill", "pause.fill", "forward.fill", "backward.fill", "gearshape",
            "checkmark.circle.fill", "exclamationmark.triangle.fill", "minus.circle.fill",
        ]
        for symbol in symbols {
            #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil, "\(symbol)")
        }
    }
}

// MARK: - AppModel wiring

@Suite("AppModel wiring")
struct AppModelWiringTests {
    /// A model on a throwaway defaults domain, with the side effects a test must not cause (a
    /// trackpad pulse, a sound) switched off.
    private static func withModel(_ body: (AppModel) throws -> Void) rethrows {
        let name = "ni2.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = Preferences(defaults: defaults)
        preferences.hapticsEnabled = false
        preferences.timerSound = false
        try body(AppModel(preferences: preferences))
    }

    @Test func powerEventsPostBannersWhenEnabled() {
        Self.withModel { model in
            model.power.onEvent?(.connected)
            #expect(model.banners.current == .power(.connected))
        }
        Self.withModel { model in
            model.preferences.showPowerAlerts = false
            model.power.onEvent?(.low(threshold: 10))
            #expect(model.banners.current == nil)
        }
    }

    @Test func finishedTimerPostsBanner() {
        Self.withModel { model in
            model.timers.onFinished?()
            #expect(model.banners.current == .timerFinished)
        }
    }

    @Test func layoutFollowsScaleAndFallsBackWithoutScreen() {
        Self.withModel { model in
            #expect(model.metrics == nil)
            #expect(model.layout.notch == AppModel.fallbackNotchSize)
            model.preferences.scale = .large
            #expect(model.layout.scale == .large)
        }
    }
}

@Suite struct HapticClickTests {
    @Test func aClickIsNotFeltTwice() {
        // Allow pressed: its button, the card closing, a notice coming with it.
        for event in [Haptics.Event.tick, .open, .close, .alert] {
            #expect(Haptics.isFelt(event, sinceUp: 0.01, sinceDown: 0.1))
            #expect(!Haptics.isFelt(event, sinceUp: 5, sinceDown: 5))
        }
        // The island opened as the button went down.
        #expect(Haptics.isFelt(.open, sinceUp: 60, sinceDown: 0.02))
    }

    @Test func aDragKeepsItsPulses() {
        #expect(!Haptics.isFelt(.tick, sinceUp: 60, sinceDown: 0.3))
        for event in [Haptics.Event.snap, .pageTurn] { #expect(!Haptics.isFelt(event, sinceUp: 0, sinceDown: 0)) }
        // Let go, the trackpad clicks by itself.
        #expect(Haptics.isFelt(.drop, sinceUp: 0.02, sinceDown: 2) && Haptics.isFelt(.drop, sinceUp: 0.17, sinceDown: 2))
        #expect(!Haptics.isFelt(.step, sinceUp: 60, sinceDown: 0.3))
        // A drag begun right after a click; a button that moves something into its place.
        #expect(!Haptics.isFelt(.snap, sinceUp: 0.3, sinceDown: 0.1))
        #expect(Haptics.isFelt(.snap, sinceUp: 0.01, sinceDown: 0.1))
    }

    /// Settings closed by its ✕ or by a click beside it was felt twice (Dec 26): macOS told of the click up to half a second late. Times as
    /// they were measured.
    @Test func aClickIsKnownAtOnce() {
        let long = -1000.0
        // ✕: down, up, and 0.04 s later the island closes; macOS still tells of a click long before.
        var clock = ClickClock()
        clock.saw(down: true, at: 100)
        clock.saw(down: false, at: 100.137)
        var since = clock.since(100.168, isPressed: false, systemDown: long, systemUp: long)
        #expect(Haptics.isFelt(.close, sinceUp: since.up, sinceDown: since.down))
        // Later by itself: felt.
        since = clock.since(102, isPressed: false, systemDown: 100, systemUp: 100.137)
        #expect(!Haptics.isFelt(.close, sinceUp: since.up, sinceDown: since.down))
        // Beside it: closed as the button goes down, before the clock was told.
        since = clock.since(110, isPressed: true, systemDown: 100, systemUp: 100.137)
        #expect(since.down == 0 && Haptics.isFelt(.close, sinceUp: since.up, sinceDown: since.down))
        // A button let go that nobody told of: just now, or when macOS says, never again after the first look.
        since = clock.since(110.1, isPressed: false, systemDown: 100, systemUp: 100.137)
        #expect(since.up == 0)
        since = clock.since(115, isPressed: false, systemDown: 110, systemUp: 110.1)
        #expect(since.up > 4)
        clock.saw(down: true, at: 120)
        since = clock.since(130, isPressed: false, systemDown: 120, systemUp: 122)
        #expect(since.up == 8 && !Haptics.isFelt(.open, sinceUp: since.up, sinceDown: since.down))
        // A short click on a slider, whose release nobody saw: over long ago, though macOS's times are a little early. A drag just let go is not.
        clock.saw(down: true, at: 140)
        since = clock.since(145, isPressed: false, systemDown: 139.8, systemUp: 139.8)
        #expect(since.up == 5)
        clock.saw(down: true, at: 150)
        since = clock.since(156, isPressed: false, systemDown: 149.9, systemUp: 139.8)
        #expect(since.up == 0)
        // None yet.
        var fresh = ClickClock()
        since = fresh.since(5, isPressed: false, systemDown: long, systemUp: long)
        #expect(!Haptics.isFelt(.tick, sinceUp: since.up, sinceDown: since.down))
    }

    /// Now Playing's line clicked: the press, and the jump to it.
    @Test func aSliderClickedIsNotFeltTwice() {
        #expect(Haptics.isFelt(.step, sinceUp: 60, sinceDown: 0.01))
        #expect(Haptics.isFelt(.step, sinceUp: 0.01, sinceDown: 0.12))
        // A key on a slider, long after any click.
        #expect(!Haptics.isFelt(.step, sinceUp: 60, sinceDown: 61))
    }
}
