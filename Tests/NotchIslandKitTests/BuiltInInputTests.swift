import Foundation
import Testing
@testable import NotchIslandKit

/// Stands in for the Mac: no test touches the real keyboard or trackpad.
private final class FakeInput: InputHardware {
    var mapping: [KeyMapping]? = []
    var ignores: Bool? = false
    var works = true
    var mouse: ((Bool) -> Void)?

    func keyMapping() -> [KeyMapping]? { mapping }
    func allKeys() -> [UInt64] { KeyboardKeys.all(topRow: nil) }
    func setKeyMapping(_ mapping: [KeyMapping]) -> Bool {
        if works { self.mapping = mapping }
        return works
    }
    var ignoresTrackpadWithMouse: Bool? { ignores }
    func setIgnoresTrackpadWithMouse(_ ignores: Bool) -> Bool {
        if works { self.ignores = ignores }
        return works
    }
    func watchMouse(_ changed: @escaping (Bool) -> Void) { mouse = changed }
    func stopWatchingMouse() { mouse = nil }
}

@MainActor @Suite struct BuiltInInputTests {
    private let mac = FakeInput()
    private let defaults: UserDefaults
    private let capsToEscape = [KeyMapping(from: 0x7_0000_0039, to: 0x7_0000_0029)]

    init() throws { defaults = try #require(UserDefaults(suiteName: "BuiltInInputTests-\(UUID().uuidString)")) }

    private func input() -> BuiltInInput { BuiltInInput(hardware: mac, defaults: defaults) }

    @Test func theKeyboardGoesOffAtOnceAndComesBackAsItWas() {
        mac.mapping = capsToEscape
        let input = input()
        input.setKeyboard(off: true)
        #expect(input.isKeyboardOff)
        #expect(mac.mapping?.count == mac.allKeys().count && mac.mapping?.allSatisfy { $0.to == KeyMapping.nothing } == true)
        input.setKeyboard(off: false)
        #expect(!input.isKeyboardOff && mac.mapping == capsToEscape)
    }

    @Test(arguments: [ActivitySignals.Edge.screenLocked, .systemWillSleep, .sessionDidResignActive])
    func thePasswordCanBeTyped(_ edge: ActivitySignals.Edge) {
        let input = input()
        input.setKeyboard(off: true)
        input.activityChanged(edge)
        #expect(!input.isKeyboardOff && mac.mapping == [])
    }

    @Test func theTrackpadAsksFirst() {
        let input = input()
        input.requestTrackpad(off: true)
        #expect(input.asksForTrackpad && !input.isTrackpadOff && mac.ignores == false)
        input.cancelTrackpad()
        #expect(!input.asksForTrackpad && mac.ignores == false)
        // A yes without the question does nothing.
        input.confirmTrackpad()
        #expect(mac.ignores == false)
        input.requestTrackpad(off: true)
        input.confirmTrackpad()
        #expect(input.isTrackpadOff && !input.asksForTrackpad && mac.ignores == true)
        input.requestTrackpad(off: false)
        #expect(!input.isTrackpadOff && mac.ignores == false)
    }

    @Test func quittingGivesBothBack() {
        let input = input()
        input.setKeyboard(off: true)
        input.requestTrackpad(off: true)
        input.confirmTrackpad()
        input.stop()
        #expect(mac.mapping == [] && mac.ignores == false)
    }

    @Test func theNextStartGivesBackWhatAKilledOneLeft() {
        mac.mapping = capsToEscape
        let killed = input()
        killed.setKeyboard(off: true)
        killed.requestTrackpad(off: true)
        killed.confirmTrackpad()
        input().start()
        #expect(mac.mapping == capsToEscape && mac.ignores == false)
    }

    /// Put on in System Settings, it is the user's and stays.
    @Test func theUsersOwnTrackpadSettingStays() {
        mac.ignores = true
        let input = input()
        input.start()
        input.shown()
        #expect(input.isTrackpadOff)
        input.stop()
        #expect(mac.ignores == true)
    }

    @Test func aRefusalIsShownNotHidden() {
        mac.works = false
        let input = input()
        input.setKeyboard(off: true)
        #expect(!input.isKeyboardOff && input.keyboardFailed)
        input.requestTrackpad(off: true)
        input.confirmTrackpad()
        #expect(!input.isTrackpadOff && input.trackpadFailed)
    }

    @Test func theMouseIsFollowedWhileThePageShows() {
        let input = input()
        input.shown()
        mac.mouse?(true)
        #expect(input.hasMouse)
        input.hidden()
        #expect(mac.mouse == nil)
    }

    @Test func theTopRowIsReadFromTheKeyboard() {
        let keys = KeyboardKeys.all(topRow: "0x0007003a,0x00ff0005,0x0007003f,0x0001009b,0x00070040,0x000c0abc")
        #expect(keys.contains(0xC_0000_0ABC) && keys.contains(0xFF_0000_0005) && keys.contains(0x1_0000_009B))
        #expect(keys.contains(0x7_0000_0004) && keys.contains(0x7_0000_00E7) && Set(keys).count == keys.count)
    }
}
