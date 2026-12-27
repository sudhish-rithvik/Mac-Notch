import Foundation

/// Music's own "When song changes" notification (Music ▸ Settings ▸ General ▸ Notifications), a
/// second banner beside the island's new title. While the island shows new titles (and
/// Music ▸ New Song ▸ "Turn off Music's song notification" is on) it is switched off in
/// Music's own settings; switched back to what it was as soon as that no longer holds, and on quit.
///
/// What Music had is kept in our defaults until it is put back, so a crash in between still
/// restores the user's own choice at the next quiet → loud change.
@MainActor
final class MusicNotifications {
    /// Music's settings are read and written off the main thread: macOS may first ask whether the app may (seen: the launch stood
    /// still until its question was answered).
    private nonisolated static let queue = DispatchQueue(label: "ni.music-notifications", qos: .utility)

    private nonisolated static var domain: CFString { "com.apple.Music" as CFString }
    private nonisolated static var key: CFString { "userWantsPlaybackNotifications" as CFString }
    /// What Music had before we turned it off: true, false, or absent ("unset", Music's default: on).
    private nonisolated static let savedKey = "ni2.musicNotifications.saved"

    private nonisolated(unsafe) let defaults: UserDefaults
    private var applied: Bool?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// `quiet`: Music's song notification should be off now. Writes only on a change.
    func apply(quiet: Bool) {
        guard applied != quiet else { return }
        applied = quiet
        Self.queue.async { [self] in if quiet { silence() } else { restore() } }
    }

    /// The app quits: Music has its own setting back first (within a second).
    func stop() {
        apply(quiet: false)
        let done = DispatchSemaphore(value: 0)
        Self.queue.async { done.signal() }
        _ = done.wait(timeout: .now() + 1)
    }

    private nonisolated func silence() {
        if defaults.object(forKey: Self.savedKey) == nil {
            let current = CFPreferencesCopyAppValue(Self.key, Self.domain) as? Bool
            defaults.set(current.map { $0 ? "true" : "false" } ?? "unset", forKey: Self.savedKey)
        }
        write(false)
        Log.media.notice("Music song notification off")
    }

    private nonisolated func restore() {
        guard let saved = defaults.string(forKey: Self.savedKey) else { return }
        switch saved {
        case "true": write(true)
        case "false": write(false)
        default: write(nil)
        }
        defaults.removeObject(forKey: Self.savedKey)
        Log.media.notice("Music song notification restored (\(saved, privacy: .public))")
    }

    private nonisolated func write(_ value: Bool?) {
        CFPreferencesSetAppValue(Self.key, value.map { $0 as CFBoolean } ?? nil, Self.domain)
        CFPreferencesAppSynchronize(Self.domain)
    }
}
