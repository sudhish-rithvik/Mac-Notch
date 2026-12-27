import AppKit

/// A Space of the app's own, shown beside the user's.
///
/// * **`stage`**, at the level of the user's Spaces (0): the island and Settings stand still in it while the user goes from Space to
///   Space. A window on all Spaces (`.canJoinAllSpaces`, `.stationary` or not) is moved out with the Space that leaves and put back once
///   the next has arrived: the island was gone for 0.6 s at every change and unseen to its own animations (`occlusionState`; filmed,
///   Dec 26 2026). Windows of Spaces at one level lie in the order of their window levels, as if they were in one: open menus and Control
///   Center over the island, the apps under it.
/// * **Over the Lock Screen** (`lockScreenLevel`), for one small window. The Lock Screen is a Space of its own that lies over all others: a
///   window of any level below it is not seen. Its own notifications are at 400, the Lock Screen itself at 300. Nothing here touches the
///   Lock Screen itself, its password field or the keyboard.
///
/// macOS has no public way to either. The window server's own calls are looked up when needed; on a system without them the island is on all
/// Spaces as any window can be, and nothing is shown on the Lock Screen.
final class OwnSpace {
    private struct Calls {
        typealias Connection = @convention(c) () -> Int32
        typealias Create = @convention(c) (Int32, Int32, Int32) -> UInt64
        typealias SetLevel = @convention(c) (Int32, UInt64, Int32) -> Int32
        typealias Spaces = @convention(c) (Int32, CFArray) -> Int32
        typealias Add = @convention(c) (Int32, UInt64, CFArray, Int32) -> Int32
        typealias Destroy = @convention(c) (Int32, UInt64) -> Int32

        let connection: Connection, create: Create, setLevel: SetLevel, show: Spaces, hide: Spaces, add: Add, destroy: Destroy

        init?() {
            let all = UnsafeMutableRawPointer(bitPattern: -2)
            func call<T>(_ name: String, _: T.Type) -> T? { dlsym(all, name).map { unsafeBitCast($0, to: T.self) } }
            guard let connection = call("SLSMainConnectionID", Connection.self), let create = call("SLSSpaceCreate", Create.self),
                  let setLevel = call("SLSSpaceSetAbsoluteLevel", SetLevel.self), let show = call("SLSShowSpaces", Spaces.self),
                  let hide = call("SLSHideSpaces", Spaces.self),
                  let add = call("SLSSpaceAddWindowsAndRemoveFromSpaces", Add.self),
                  let destroy = call("SLSSpaceDestroy", Destroy.self) else { return nil }
            (self.connection, self.create, self.setLevel, self.show, self.hide, self.add, self.destroy)
                = (connection, create, setLevel, show, hide, add, destroy)
        }
    }

    private static let calls = Calls()
    static var isAvailable: Bool { calls != nil }

    static let lockScreenLevel: Int32 = 400

    /// Made with the first window that goes there, and kept: it goes with the app.
    static let stage = OwnSpace(level: 0)

    private let calls: Calls
    private let id: UInt64

    init?(level: Int32) {
        guard let calls = Self.calls else { return nil }
        let connection = calls.connection()
        id = calls.create(connection, 1, 0)
        guard id != 0 else { return nil }
        self.calls = calls
        _ = calls.setLevel(connection, id, level)
        _ = calls.show(connection, [id] as CFArray)
    }

    /// `window`, on the screen already, moves here from every other Space, and stays through every order out and in.
    func take(_ window: NSWindow) {
        guard window.windowNumber > 0 else { return }
        _ = calls.add(calls.connection(), id, [window.windowNumber] as CFArray, 7)
    }

    /// After its window has been ordered out.
    func close() {
        _ = calls.hide(calls.connection(), [id] as CFArray)
        _ = calls.destroy(calls.connection(), id)
    }
}

extension NSWindow {
    /// Orders the window in where a change of Space does not move it (`OwnSpace.stage`); on a system without that, onto the active Space.
    func orderFrontOnStage() {
        guard let stage = OwnSpace.stage else {
            if orderFrontOnActiveSpace() { Log.window.error("window ordered in off the active Space: moved to it") }
            return
        }
        orderFrontRegardless()
        stage.take(self)
    }

    /// Where the user is, whichever Space that is. AppKit calls a window in a Space of our own on no active one.
    var isWhereTheUserIs: Bool { OwnSpace.stage != nil || isOnActiveSpace }
}
