import AppKit

/// The first launch on a Mac: what the features that are on need is asked for then, one question of macOS's after the other, so nobody has to
/// look for a switch in Settings. Each is asked once, ever; one refused is left alone (About ▸ Permissions says what it would turn on).
///
/// A Mac that had NotchIsland before is asked nothing: `start` takes the round for had there.
final class PermissionRound {
    /// The order. The sound first: music that already plays asks for it by itself at that moment, and the two are one question then. The two
    /// that are switched on in System Settings last, Input Monitoring before Accessibility: macOS may want the app opened again for it, and the
    /// key taps, which would ask for it on their own, start only with Accessibility.
    nonisolated static let order: [PermissionKind] = [.systemAudio, .calendars, .inputMonitoring, .accessibility]
    /// What is still to be asked. Absent: never looked at.
    nonisolated static let key = "ni2.permissions.toAsk"

    struct Hooks {
        /// The app itself, not a test nor a copy under another name (`NI_FIRST_LAUNCH=1`: a copy too, to try it).
        var isTheApp: () -> Bool = { Bundle.main.bundleIdentifier == "com.davidvarga.notchisland" || PermissionRound.isTried }
        /// Something that is on uses it.
        var isNeeded: (PermissionKind) -> Bool = { _ in false }
        var status: (PermissionKind) -> PermissionStatus = { PermissionProbe.status($0) }
        /// Puts macOS's question up and comes back at once.
        var ask: (PermissionKind) -> Void = { _ in }
        /// A question of macOS's or System Settings is on screen: someone is at it.
        var isAttended: () -> Bool = { PermissionRound.isAtIt }
        /// An app is in full screen: the two given in System Settings wait for its end, for it would take the user out of a film.
        var isFullScreen: () -> Bool = { false }
        /// macOS has a question for it at all: since 27.3 none for Accessibility, whose list is opened at once.
        var hasQuestion: (PermissionKind) -> Bool = { $0 != .accessibility || !PermissionKind.isAccessibilityByHand }
        /// Opens the switch in System Settings: macOS put no question up for it.
        var openSwitch: (PermissionKind) -> Void = { $0.openSettings() }
        /// One was answered (allowed or not).
        var answered: (PermissionKind) -> Void = { _ in }
        var pause: (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    }

    nonisolated static let isTried = ProcessInfo.processInfo.environment["NI_FIRST_LAUNCH"] == "1"

    var hooks = Hooks()
    /// It asks now: nothing else asks for a permission by itself meanwhile.
    private(set) var isRunning = false
    private let defaults: UserDefaults
    private var task: Task<Void, Never>?

    /// The island is seen first.
    nonisolated static let settle: Duration = .seconds(2)
    nonisolated static let look: Duration = .milliseconds(500)
    /// Looks with nobody at it after which a question counts as refused: closed without the switch turned on (nothing says so).
    /// (Eight seconds: between the question and its switch, System Settings has to open.)
    nonisolated static let looksGone = 16
    /// The same for one that was never seen on screen: macOS may take a moment to put it up, and System Settings one to open.
    nonisolated static let looksUnseen = 30
    /// Looks after which macOS puts no question up any more, and the switch itself is opened.
    nonisolated static let looksToOpen = 4
    nonisolated static let fullScreenLook: Duration = .seconds(3)
    /// Looks after which the next is asked whatever became of this one (five minutes).
    nonisolated static let looksAtMost = 600

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    private var left: [PermissionKind] {
        get { (defaults.stringArray(forKey: Self.key) ?? []).compactMap(PermissionKind.init(rawValue:)) }
        set { defaults.set(newValue.map(\.rawValue), forKey: Self.key) }
    }

    /// `isNew`: NotchIsland has never run here. A round the app was quit in goes on where it was.
    func start(isNew: Bool) {
        guard hooks.isTheApp(), task == nil else { return }
        if defaults.stringArray(forKey: Self.key) == nil { left = isNew || Self.isTried ? Self.order : [] }
        guard !left.isEmpty else { return }
        isRunning = true
        task = Task { [weak self] in
            await self?.hooks.pause(Self.settle)
            while !Task.isCancelled, let self, let kind = self.left.first {
                if Self.isSwitch(kind), self.hooks.isNeeded(kind), !self.hooks.status(kind).isAllowed, self.hooks.isFullScreen() {
                    await self.hooks.pause(Self.fullScreenLook)
                    continue
                }
                // Off the list before it is asked: whatever happens to the app now, it is not asked twice.
                self.left.removeFirst()
                await self.ask(kind)
            }
            guard !Task.isCancelled else { return }
            self?.isRunning = false
            Log.system.notice("first launch: every permission asked for")
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        isRunning = false
    }

    /// Given by a switch in System Settings, not by a button in macOS's question.
    nonisolated static func isSwitch(_ kind: PermissionKind) -> Bool { kind == .inputMonitoring || kind == .accessibility }

    private func ask(_ kind: PermissionKind) async {
        let status = hooks.status(kind)
        guard hooks.isNeeded(kind), !status.isAllowed else { return }
        // Refused before (an earlier copy of the app): macOS puts no question up any more. (Accessibility says "denied" to all.)
        guard status != .denied || kind == .accessibility else {
            return Log.system.notice("first launch: \(kind.rawValue, privacy: .public) was refused before")
        }
        Log.system.notice("first launch: asks for \(kind.rawValue, privacy: .public)")
        hooks.ask(kind)
        let isAllowed = await answer(to: kind)
        guard !Task.isCancelled else { return }
        Log.system.notice("first launch: \(kind.rawValue, privacy: .public) \(isAllowed ? "allowed" : "not allowed", privacy: .public)")
        hooks.answered(kind)
    }

    /// Waits for the answer. Allow and Don't Allow are told apart by macOS for the sound and the calendars; the other two are only ever "not
    /// allowed" until the switch is on, so nobody being at it any more counts as no.
    private func answer(to kind: PermissionKind) async -> Bool {
        let isSwitch = Self.isSwitch(kind)
        var wasSeen = false, away = 0
        for look in 1...Self.looksAtMost {
            await hooks.pause(Self.look)
            guard !Task.isCancelled else { return false }
            let status = hooks.status(kind)
            if status.isAllowed { return true }
            if !isSwitch, status == .denied { return false }
            if isSwitch, !wasSeen, look == (hooks.hasQuestion(kind) ? Self.looksToOpen : 1), !hooks.isAttended() || !hooks.hasQuestion(kind) {
                Log.system.notice("first launch: no question seen for \(kind.rawValue, privacy: .public), its switch opened")
                hooks.openSwitch(kind)
                away = 0
                continue
            }
            if hooks.isAttended() {
                wasSeen = true
                away = 0
            } else {
                away += 1
                if away >= (wasSeen ? Self.looksGone : Self.looksUnseen) { return false }
            }
        }
        return false
    }

    // MARK: Who is at it

    /// The programs that show macOS's permission questions, and where two of them are answered. System Settings only with its window in sight:
    /// it goes on running long after it was closed or left.
    private static let askers = ["com.apple.accessibility.universalAccessAuthWarn", "com.apple.UserNotificationCenter", PermissionsSection.systemSettingsID]

    private static var isAtIt: Bool {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []
        let owners = Set(list.compactMap { $0[kCGWindowOwnerPID] as? pid_t })
        return owners.contains { pid in
            guard let bundle = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier else { return false }
            return askers.contains { $0.caseInsensitiveCompare(bundle) == .orderedSame }
        }
    }
}
