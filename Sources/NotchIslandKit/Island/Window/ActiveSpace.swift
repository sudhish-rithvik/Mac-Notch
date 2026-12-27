import AppKit

// A window that is on every Space (`.canJoinAllSpaces`) and kept for as long as the app runs can be
// held on one Space by the window server all the same: ordered in anywhere else it is "visible"
// and not on the screen. Seen with Settings' kept window (October 7 2026: Settings grew empty) and
// with the menu-bar guard's strip (October 11: the strip "covered" the band on a full-screen Space
// while it was on another, and the menu bar came down at the notch). Its behaviour set again, or
// `.moveToActiveSpace`, does not free it (tried on the live window); moved to the active Space by
// the window server, it is on every Space again.

extension NSWindow {
    /// Orders the window in, and onto the active Space if it came in off it. True if it had to be
    /// moved.
    @discardableResult
    func orderFrontOnActiveSpace() -> Bool {
        if !isVisible { rejoinAllSpaces() }
        orderFrontRegardless()
        guard !isOnActiveSpace else { return false }
        ActiveSpace.move(self)
        rejoinAllSpaces()
        orderFrontRegardless()
        return true
    }

    private func rejoinAllSpaces() {
        guard collectionBehavior.contains(.canJoinAllSpaces) else { return }
        collectionBehavior.remove(.canJoinAllSpaces)
        collectionBehavior.insert(.canJoinAllSpaces)
    }
}

/// The Space a display shows, as the window server has it.
nonisolated struct SpaceInFront: Sendable, Equatable {
    var id: UInt64
    /// One of its own for an app in full screen, or for two side by side.
    var isFullscreen: Bool
    /// The app that has it to itself.
    var owner: pid_t?

    /// Out of what the window server says of every display (`SLSCopyManagedDisplaySpaces`): `display`'s, or the one Space all of them share
    /// (System Settings ▸ Displays have separate Spaces, off).
    init?(_ displays: [[String: Any]], display: String?) {
        let entry = displays.first { $0["Display Identifier"] as? String == display } ?? (displays.count == 1 ? displays[0] : nil)
        guard let current = entry?["Current Space"] as? [String: Any], let id = current["id64"] as? UInt64 else { return nil }
        self.id = id
        isFullscreen = current["type"] as? Int == 4
        let tiles = (current["TileLayoutManager"] as? [String: Any])?["TileSpaces"] as? [[String: Any]]
        owner = isFullscreen && (tiles?.count ?? 1) == 1 ? (current["pid"] as? Int).map(pid_t.init) : nil
    }
}

enum ActiveSpace {
    private typealias Displays = @convention(c) (Int32) -> Unmanaged<CFArray>?

    /// On any thread: a question to the window server (~1 ms). Nil on a system without the call.
    nonisolated static func inFront(on display: CGDirectDisplayID) -> SpaceInFront? {
        let all = UnsafeMutableRawPointer(bitPattern: -2)
        guard let connection = dlsym(all, "SLSMainConnectionID"), let displays = dlsym(all, "SLSCopyManagedDisplaySpaces"),
              let list = unsafeBitCast(displays, to: Displays.self)(unsafeBitCast(connection, to: ConnectionID.self)())?
                .takeRetainedValue() as? [[String: Any]] else { return nil }
        let uuid = CGDisplayCreateUUIDFromDisplayID(display).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String }
        return SpaceInFront(list, display: uuid)
    }

    private typealias ConnectionID = @convention(c) () -> Int32
    private typealias Current = @convention(c) (Int32) -> UInt64
    private typealias MoveToSpace = @convention(c) (Int32, CFArray, UInt64) -> Void

    /// SkyLight's own, not in the headers: looked up once, nothing done on a system without them.
    private static let skyLight: (ConnectionID, Current, MoveToSpace)? = {
        let all = UnsafeMutableRawPointer(bitPattern: -2)
        guard let connection = dlsym(all, "SLSMainConnectionID"), let active = dlsym(all, "SLSGetActiveSpace"),
              let move = dlsym(all, "SLSMoveWindowsToManagedSpace") else { return nil }
        return (unsafeBitCast(connection, to: ConnectionID.self), unsafeBitCast(active, to: Current.self),
                unsafeBitCast(move, to: MoveToSpace.self))
    }()

    static func move(_ window: NSWindow) {
        guard let (connection, active, move) = skyLight, window.windowNumber > 0 else { return }
        let id = connection()
        move(id, [window.windowNumber] as CFArray, active(id))
    }
}
