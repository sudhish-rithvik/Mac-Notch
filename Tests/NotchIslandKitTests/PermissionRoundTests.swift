import Foundation
import Testing
@testable import NotchIslandKit

// The first launch's questions, one after the other. No real permission is read or asked for here.

@Suite @MainActor struct PermissionRoundTests {
    /// Someone in front of the Mac: how each question is answered, and after how many looks.
    final class Someone {
        enum Answer { case allows, refuses, ignores }
        var answers: [PermissionKind: Answer] = [:]
        var unneeded: Set<PermissionKind> = []
        var allowed: Set<PermissionKind> = []
        var refused: Set<PermissionKind> = []
        /// Macs differ in what is seen of the question.
        var questionIsSeen = true
        /// Looks until the app in full screen is left.
        var filmFor = 0
        /// macOS 27.3 has no question for Accessibility.
        var hasQuestions = true
        private(set) var opened: [PermissionKind] = []
        private(set) var asked: [PermissionKind] = []
        private(set) var answered: [PermissionKind] = []
        private(set) var mostAtOnce = 0
        private(set) var looks = 0
        private var up: [PermissionKind: Int] = [:]

        func hooks() -> PermissionRound.Hooks {
            var hooks = PermissionRound.Hooks()
            hooks.isTheApp = { true }
            hooks.isNeeded = { !self.unneeded.contains($0) }
            hooks.status = { kind in
                if self.allowed.contains(kind) { return .allowed }
                if self.refused.contains(kind) { return .denied }
                // As macOS has it: Accessibility never says that it was not asked for.
                return kind == .accessibility ? .denied : .notAsked
            }
            hooks.ask = { kind in
                self.asked.append(kind)
                self.up[kind] = 4
                self.mostAtOnce = max(self.mostAtOnce, self.up.count)
            }
            hooks.isAttended = { self.questionIsSeen && !self.up.isEmpty }
            hooks.answered = { self.answered.append($0) }
            hooks.isFullScreen = { self.looks < self.filmFor }
            hooks.openSwitch = { self.opened.append($0) }
            hooks.hasQuestion = { self.hasQuestions || $0 != .accessibility }
            hooks.pause = { _ in
                self.looks += 1
                for (kind, left) in self.up {
                    let answer = self.answers[kind] ?? .allows
                    guard answer != .ignores else { continue }
                    guard left == 0 else { self.up[kind] = left - 1; continue }
                    self.up[kind] = nil
                    if answer == .allows { self.allowed.insert(kind) }
                    // Closed without the switch turned on: macOS tells nobody.
                    else if kind == .systemAudio || kind == .calendars { self.refused.insert(kind) }
                }
                await Task.yield()
            }
            return hooks
        }
    }

    private let defaults: UserDefaults
    init() { defaults = UserDefaults(suiteName: "PermissionRoundTests.\(UUID().uuidString)")! }

    private func run(_ someone: Someone, isNew: Bool = true) async {
        let round = PermissionRound(defaults: defaults)
        round.hooks = someone.hooks()
        round.start(isNew: isNew)
        while round.isRunning { await Task.yield() }
    }

    @Test func aNewMacIsAskedForEverythingOneAfterTheOther() async {
        let someone = Someone()
        await run(someone)
        #expect(someone.asked == [.systemAudio, .calendars, .inputMonitoring, .accessibility])
        #expect(someone.answered == someone.asked)
        #expect(someone.mostAtOnce == 1)
        #expect(someone.allowed.count == 4)
    }

    @Test func aNoIsTakenAndTheNextIsAsked() async {
        let someone = Someone()
        someone.answers = [.systemAudio: .refuses, .calendars: .refuses, .inputMonitoring: .refuses, .accessibility: .refuses]
        await run(someone)
        #expect(someone.asked == PermissionRound.order)
        #expect(someone.mostAtOnce == 1)
        #expect(someone.allowed.isEmpty)
    }

    /// The question's window not recognized: the next one waits longer, and comes all the same.
    @Test func aQuestionThatIsNotSeenDoesNotHoldTheOthersUp() async {
        let someone = Someone()
        someone.questionIsSeen = false
        someone.answers = [.inputMonitoring: .refuses]
        await run(someone)
        #expect(someone.asked == PermissionRound.order)
        #expect(someone.looks < PermissionRound.looksAtMost)
        // The switches themselves are put in front of the user then, and only those: the other two are answered in the question.
        #expect(someone.opened == [.inputMonitoring, .accessibility])
    }

    @Test func oneLeftUpIsWaitedForAndGivenUpInTheEnd() async {
        let someone = Someone()
        someone.answers = [.calendars: .ignores]
        await run(someone)
        #expect(someone.asked == PermissionRound.order)
        #expect(someone.looks > PermissionRound.looksAtMost)
    }

    @Test func whatIsAllowedOrOffIsNotAskedFor() async {
        let someone = Someone()
        someone.allowed = [.inputMonitoring]
        someone.unneeded = [.calendars]
        await run(someone)
        #expect(someone.asked == [.systemAudio, .accessibility])
    }

    /// macOS 27.3: nothing comes up for Accessibility, so its list is opened at once and waited at.
    @Test func whereMacOSHasNoQuestionTheListIsOpened() async {
        let someone = Someone()
        someone.hasQuestions = false
        await run(someone)
        #expect(someone.opened == [.accessibility])
        #expect(someone.allowed.count == 4)
    }

    /// The steps lie beside System Settings, never on it while there is room, and always on the screen.
    @Test func theGuideLiesBesideSystemSettings() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 944), card = CGSize(width: 320, height: 360)
        for window in [CGRect(x: 105, y: 112, width: 740, height: 803), CGRect(x: 760, y: 60, width: 740, height: 803), CGRect(x: 380, y: -300, width: 760, height: 500)] {
            let place = CGRect(origin: OverrideGuide.origin(of: card, beside: window, on: screen), size: card)
            #expect(screen.contains(place))
            if window.width < 760 { #expect(!place.intersects(window)) }
        }
    }

    /// System Settings' own words, or the English ones: never a key.
    @Test func theStepsNameTheButtons() {
        #expect(OverrideLabels.label("NO SUCH KEY", "Allow") == "Allow")
        let steps = OverrideLabels.steps(app: "NotchIsland").joined()
        #expect(!steps.contains("ACCESSIBILITY_") && !steps.contains("BYPASS_") && steps.contains(OverrideLabels.allow))
    }

    /// System Settings would take the user out of an app in full screen: those two wait until it is left, the others come over it.
    @Test func theSwitchesWaitForTheEndOfAFilm() async {
        let someone = Someone()
        someone.filmFor = 60
        var askedInTheFilm: [PermissionKind] = []
        let round = PermissionRound(defaults: defaults)
        round.hooks = someone.hooks()
        let ask = round.hooks.ask
        round.hooks.ask = { kind in
            if someone.looks < someone.filmFor { askedInTheFilm.append(kind) }
            ask(kind)
        }
        round.start(isNew: true)
        while round.isRunning { await Task.yield() }
        #expect(askedInTheFilm == [.systemAudio, .calendars])
        #expect(someone.asked == PermissionRound.order && someone.allowed.count == 4 && someone.opened.isEmpty)
    }

    /// macOS puts no question up for what was refused once: it is not waited for.
    @Test func whatWasRefusedBeforeIsNotAskedFor() async {
        let someone = Someone()
        someone.refused = [.inputMonitoring]
        await run(someone)
        #expect(someone.asked == [.systemAudio, .calendars, .accessibility])
    }

    @Test func nobodyIsAskedTwice() async {
        let first = Someone()
        first.answers = [.calendars: .refuses]
        await run(first)
        let second = Someone()
        await run(second)
        #expect(second.asked.isEmpty)
    }

    @Test func aMacThatHadTheAppIsAskedNothing() async {
        let someone = Someone()
        await run(someone, isNew: false)
        #expect(someone.asked.isEmpty)
        // Nor at a later launch.
        await run(someone, isNew: true)
        #expect(someone.asked.isEmpty)
    }

    /// macOS opens the app again for Input Monitoring: the rest is asked then, and that one not again.
    @Test func aRoundTheAppWasQuitInGoesOn() async {
        let someone = Someone()
        someone.answers = [.inputMonitoring: .ignores]
        let round = PermissionRound(defaults: defaults)
        round.hooks = someone.hooks()
        round.start(isNew: true)
        while someone.asked.last != .inputMonitoring { await Task.yield() }
        round.stop()
        #expect(!round.isRunning)
        let later = Someone()
        await run(later, isNew: false)
        #expect(later.asked == [.accessibility])
    }

    @Test func aCopyOrATestAsksForNothing() async {
        let someone = Someone()
        let round = PermissionRound(defaults: defaults)
        round.hooks = someone.hooks()
        round.hooks.isTheApp = { false }
        round.start(isNew: true)
        #expect(!round.isRunning)
        #expect(defaults.object(forKey: PermissionRound.key) == nil)
    }

    @Test func itIsNoSetting() { #expect(!AppSettingsStore.isSetting(PermissionRound.key)) }
}
