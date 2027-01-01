import Foundation

/// The MacBook's own keyboard and trackpad, switched off and on from the Input page. Other keyboards and mice are never touched.
///
/// There is always a way back: the keyboard is on again as soon as the Mac locks or sleeps (its password has to be typed), and
/// the trackpad is only off while a mouse is connected (macOS's own rule). Both are on again when the app quits, or at its next
/// start had it been killed.
@Observable final class BuiltInInput {
    private(set) var isKeyboardOff = false
    private(set) var isTrackpadOff = false
    /// The question before the trackpad goes off is on the page.
    private(set) var asksForTrackpad = false
    private(set) var hasMouse = false
    /// The Mac did not do as it was told.
    private(set) var keyboardFailed = false
    private(set) var trackpadFailed = false

    @ObservationIgnored private let hardware: any InputHardware
    @ObservationIgnored private let defaults: UserDefaults

    nonisolated enum Key {
        /// The keyboard's mapping from before it went off; there only while it is off.
        static let keyboardBefore = "ni2.input.keyboardBefore"
        /// The trackpad's switch was put on here, not in System Settings.
        static let trackpadOff = "ni2.input.trackpadOff"
    }

    init(hardware: any InputHardware = MacInputHardware(), defaults: UserDefaults = .standard) {
        self.hardware = hardware
        self.defaults = defaults
    }

    // MARK: Lifecycle

    /// Gives back what a killed run left off.
    func start() { restore() }

    func stop() {
        hidden()
        restore()
    }

    /// The Mac locks, sleeps or goes to another user: the password is typed on this keyboard.
    func activityChanged(_ edge: ActivitySignals.Edge) {
        switch edge {
        case .screenLocked, .systemWillSleep, .sessionDidResignActive: setKeyboard(off: false)
        default: break
        }
    }

    /// The page is in front: the trackpad's switch may have been changed in System Settings.
    func shown() {
        isTrackpadOff = hardware.ignoresTrackpadWithMouse ?? false
        hardware.watchMouse { [weak self] connected in
            guard let self, connected != hasMouse else { return }
            hasMouse = connected
        }
    }

    func hidden() {
        asksForTrackpad = false
        hardware.stopWatchingMouse()
    }

    private func restore() {
        setKeyboard(off: false)
        if defaults.bool(forKey: Key.trackpadOff) { setTrackpad(off: false) }
    }

    // MARK: Keyboard

    func setKeyboard(off: Bool) {
        keyboardFailed = false
        if off {
            guard !isKeyboardOff else { return }
            guard let before = hardware.keyMapping(), let kept = try? JSONEncoder().encode(before) else {
                keyboardFailed = true
                return
            }
            // Written first: killed right after, the next start still finds it.
            defaults.set(kept, forKey: Key.keyboardBefore)
            guard hardware.setKeyMapping(hardware.allKeys().map { KeyMapping(from: $0, to: KeyMapping.nothing) }) else {
                hardware.setKeyMapping(before)
                defaults.removeObject(forKey: Key.keyboardBefore)
                keyboardFailed = true
                return
            }
            isKeyboardOff = true
        } else {
            guard let kept = defaults.data(forKey: Key.keyboardBefore) else { return }
            let before = (try? JSONDecoder().decode([KeyMapping].self, from: kept)) ?? []
            guard hardware.setKeyMapping(before) else {
                keyboardFailed = true
                return
            }
            defaults.removeObject(forKey: Key.keyboardBefore)
            isKeyboardOff = false
        }
        Log.system.notice("built-in keyboard off: \(off, privacy: .public)")
    }

    // MARK: Trackpad

    /// The switch: off only after a yes (`confirmTrackpad`), on again at once.
    func requestTrackpad(off: Bool) {
        if off { asksForTrackpad = !isTrackpadOff } else { setTrackpad(off: false) }
    }

    func cancelTrackpad() { asksForTrackpad = false }

    func confirmTrackpad() {
        guard asksForTrackpad else { return }
        setTrackpad(off: true)
    }

    private func setTrackpad(off: Bool) {
        asksForTrackpad = false
        if off { defaults.set(true, forKey: Key.trackpadOff) }
        trackpadFailed = !hardware.setIgnoresTrackpadWithMouse(off)
        isTrackpadOff = hardware.ignoresTrackpadWithMouse ?? false
        if !isTrackpadOff { defaults.removeObject(forKey: Key.trackpadOff) }
        Log.system.notice("built-in trackpad off: \(self.isTrackpadOff, privacy: .public)")
    }
}
