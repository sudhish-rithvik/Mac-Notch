import AppKit
import CoreGraphics

/// Which apps have a full-screen window (a native full-screen space, or a borderless window that
/// covers the screen) on the notch screen. The island steps aside only when one of them is the app
/// playing the current media — a video gone full screen — never for full-screen apps as such.
///
/// Event-driven: the window list is read only when the active space changes, an app activates or
/// quits, or the displays change, plus a few re-reads while a space switch settles. The read
/// (`CGWindowListCopyWindowInfo`: owners, layers and bounds only, no screen-recording permission)
/// runs off the main thread.
///
/// The user in another Space: what is read there is what there is, at once. The window server names a
/// Space the one in front only as the switch lands, with every window in its place (measured, Dec 26 2026);
/// waiting for two reads to agree kept the music's pill away for another second after a full-screen video.
/// In the same Space a read can miss a window that is there (a full screen being entered or left, or a
/// system that does not name its Spaces), so there reads only ever add apps at once; an app is removed
/// only when two settled reads, a moment apart, agree it is gone. (Publishing every read made the island
/// flash its pill and restart the media-key tap on each switch, and switched the menu-bar guard off for
/// 0.7 s at a time.)
@Observable final class FullscreenMonitor {
    /// Bundle identifiers (or "pid:<n>" for apps without one) of the apps with a full-screen window
    /// on the notch screen.
    private(set) var fullscreenApps: Set<String> = []
    /// Those of them whose window has a toolbar over it: Safari with a page in it. A video that fills the
    /// screen has a window of its own there, with a bare title bar.
    private(set) var toolbarApps: Set<String> = []
    /// Those of them the user has only just come to. On the way through a full-screen Space to another the island keeps what it shows.
    private(set) var passing: Set<String> = []

    /// The screen to judge; set by the owner whenever the notch screen changes.
    @ObservationIgnored var screen: (() -> NSScreen?)?

    @ObservationIgnored private var observers: [(center: NotificationCenter, token: any NSObjectProtocol)] = []
    @ObservationIgnored private var recheck: Task<Void, Never>?
    @ObservationIgnored private var confirm: Task<Void, Never>?
    /// While a borderless full screen (a player covering a normal space) is up: nothing observable
    /// fires when it ends, so it is re-read now and then.
    @ObservationIgnored private var poll: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    /// A smaller set a settled read reported, waiting for a second read to agree.
    @ObservationIgnored private var pendingRemoval: Set<String>?
    /// The Space of the last read.
    @ObservationIgnored private var space: UInt64?
    @ObservationIgnored private var stay: Task<Void, Never>?

    /// When the window list is re-read after a space switch (cumulative, from the switch). A switch
    /// animates for about half a second; the later reads catch slow full-screen transitions.
    static let settleReads: [Duration] = [.milliseconds(300), .milliseconds(700), .milliseconds(1500), .seconds(3)]
    /// Gap before the read that confirms a removal.
    static let confirmDelay: Duration = .milliseconds(350)
    /// This long in a full-screen Space, and the user is there, not passing.
    static let passingTime: Duration = .milliseconds(500)
    /// Re-read interval while only a borderless full screen is up.
    static let borderlessPoll: Duration = .seconds(2)

    var isRunning: Bool { !observers.isEmpty }

    /// Idempotent.
    func start() {
        guard observers.isEmpty else { return }
        let workspace = NSWorkspace.shared.notificationCenter
        observe(NSWorkspace.activeSpaceDidChangeNotification, in: workspace, settles: true)
        observe(NSWorkspace.didActivateApplicationNotification, in: workspace, settles: false)
        observe(NSWorkspace.didTerminateApplicationNotification, in: workspace, settles: false)
        observe(NSApplication.didChangeScreenParametersNotification, in: .default, settles: true)
        evaluate(settled: true)
    }

    /// Idempotent. Reports "not full screen" once stopped.
    func stop() {
        for observer in observers { observer.center.removeObserver(observer.token) }
        observers.removeAll()
        recheck?.cancel()
        recheck = nil
        confirm?.cancel()
        confirm = nil
        poll?.cancel()
        poll = nil
        pendingRemoval = nil
        space = nil
        arrived([])
        generation &+= 1
        publish([])
    }

    private func observe(_ name: Notification.Name, in center: NotificationCenter, settles: Bool) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.changed(settles: settles) }
        }
        observers.append((center, token))
    }

    /// Re-reads now (and while things settle): the notch screen changed or became known.
    func refresh() {
        guard isRunning else { return }
        changed(settles: true)
    }

    /// `settles`: a space or screen change, which animates; an app activating or quitting does not,
    /// and gets one settled read only.
    private func changed(settles: Bool) {
        // A removal needs two settled reads after the latest change, not one from before it.
        confirm?.cancel()
        confirm = nil
        pendingRemoval = nil
        evaluate(settled: false)
        recheck?.cancel()
        let reads = settles ? Self.settleReads : [Self.settleReads[1]]
        recheck = Task { [weak self] in
            var elapsed: Duration = .zero
            for read in reads {
                try? await Task.sleep(for: read - elapsed, tolerance: .milliseconds(50))
                guard !Task.isCancelled else { return }
                elapsed = read
                self?.evaluate(settled: true)
            }
        }
    }

    private func evaluate(settled: Bool) {
        guard let screen = screen?() else {
            pendingRemoval = nil
            publish([])
            return
        }
        generation &+= 1
        let generation = generation
        let region = Self.cgFrame(of: screen)
        let band = Self.menuBarBand(of: screen)
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let display = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        Task.detached(priority: .utility) { [weak self] in
            let before = display.flatMap(ActiveSpace.inFront)
            let windows = Self.onScreenWindows()
            // Changed meanwhile: the windows may be of either.
            let space = before.flatMap { before in display.flatMap(ActiveSpace.inFront) == before ? before : nil }
            var owners = Self.fullscreenOwners(windows, screen: region, band: band, excluding: ownPID)
            if let owner = space?.owner, owner != ownPID { owners.insert(owner) }
            let borderless = !owners.isEmpty && space?.isFullscreen != true && !Self.isFullscreenSpace(windows, screen: region)
            let toolbars = Self.toolbarOwners(windows, screen: region, band: band).intersection(owners)
            await self?.apply(owners, toolbars: toolbars, space: space?.id, generation: generation, settled: settled, borderless: borderless)
        }
    }

    private func apply(_ owners: Set<pid_t>, toolbars: Set<pid_t>, space: UInt64?, generation: Int, settled: Bool, borderless: Bool) {
        guard generation == self.generation, isRunning else { return }
        poll?.cancel()
        poll = nil
        if borderless {
            poll = Task { [weak self] in
                try? await Task.sleep(for: Self.borderlessPoll, tolerance: .milliseconds(500))
                guard !Task.isCancelled else { return }
                self?.evaluate(settled: true)
            }
        }
        // Processes without a bundle identifier still count (for the menu-bar guard); ones with no
        // running application at all (the window server) do not.
        func names(_ pids: Set<pid_t>) -> Set<String> {
            Set(pids.compactMap { pid in NSRunningApplication(processIdentifier: pid).map { $0.bundleIdentifier ?? "pid:\(pid)" } })
        }
        let apps = names(owners)
        let isOtherSpace = space != nil && space != self.space
        // As this read has it for those it saw; one it did not see stays as it was, as long as it counts as there.
        let withToolbar = toolbarApps.subtracting(apps).union(names(toolbars))
        if withToolbar != toolbarApps { toolbarApps = withToolbar }
        if isOtherSpace {
            arrived(self.space == nil ? [] : apps.subtracting(fullscreenApps))
            self.space = space
        }
        let result = Self.merge(known: fullscreenApps, read: apps, isOtherSpace: isOtherSpace, settled: settled, pending: pendingRemoval)
        pendingRemoval = result.pending
        publish(result.apps)
        guard settled, result.pending != nil else { return }
        confirm?.cancel()
        confirm = Task { [weak self] in
            try? await Task.sleep(for: Self.confirmDelay, tolerance: .milliseconds(50))
            guard !Task.isCancelled else { return }
            self?.evaluate(settled: true)
        }
    }

    /// In another Space, with these in full screen there and not in the one before.
    private func arrived(_ apps: Set<String>) {
        stay?.cancel()
        stay = nil
        if passing != apps { passing = apps }
        guard !apps.isEmpty else { return }
        stay = Task { [weak self] in
            try? await Task.sleep(for: Self.passingTime, tolerance: .milliseconds(50))
            guard !Task.isCancelled else { return }
            self?.passing = []
        }
    }

    private func publish(_ apps: Set<String>) {
        if !toolbarApps.isSubset(of: apps) { toolbarApps.formIntersection(apps) }
        guard apps != fullscreenApps else { return }
        Log.window.notice("full-screen apps: \(apps.sorted().joined(separator: ", "), privacy: .public)")
        fullscreenApps = apps
    }

    // MARK: Pure parts

    /// What `read` makes of the apps `known`, and the smaller set that waits for a second settled read to agree (`pending`).
    nonisolated static func merge(known: Set<String>, read: Set<String>, isOtherSpace: Bool, settled: Bool,
                                  pending: Set<String>?) -> (apps: Set<String>, pending: Set<String>?) {
        if isOtherSpace || read.isSuperset(of: known) { return (read, nil) }
        // Something is gone. An unsettled read only contributes what it adds.
        guard settled else { return (known.union(read), pending) }
        if pending == read { return (read, nil) }
        // Additions count at once; only the removal waits for a second read to agree.
        return (known.union(read), read)
    }

    nonisolated struct WindowInfo: Sendable, Equatable {
        var pid: pid_t
        var owner: String
        var layer: Int
        var alpha: Double
        /// CoreGraphics global coordinates (top-left origin).
        var bounds: CGRect
    }

    /// The owner of the window server's full-screen backdrop and wallpaper windows.
    nonisolated static let windowManager = "WindowManager"

    /// Owners of normal-layer, visible windows of other apps that cover the whole screen.
    ///
    /// A native full-screen window on a notched screen starts below the menu-bar band, and so does
    /// a zoomed window when the Dock hides: the two have the same bounds. What tells them apart is
    /// the window manager's full-screen backdrop, a second screen-sized window of its own behind
    /// the wallpaper-level ones, present only in a full-screen space. A window that covers the band
    /// too (a borderless full-screen player) counts without it.
    nonisolated static func fullscreenOwners(_ windows: [WindowInfo], screen: CGRect, band: CGFloat,
                                             excluding ownPID: pid_t) -> Set<pid_t> {
        let isFullscreenSpace = isFullscreenSpace(windows, screen: screen)
        return Set(windows.filter { window in
            guard window.pid != ownPID, window.layer == 0, window.alpha > 0.01 else { return false }
            if covers(window.bounds, screen, top: 0) { return true }
            return isFullscreenSpace && covers(window.bounds, screen, top: band)
        }.map(\.pid))
    }

    /// Owners of a toolbar across the top of the screen. In full screen AppKit gives it a window of its own (measured, Dec 26 2026, on a
    /// 29-pt menu bar: Safari's at y 29, 52 pt high; over a video Safari shows in full screen only a title bar, at y 28, 33 pt high).
    nonisolated static func toolbarOwners(_ windows: [WindowInfo], screen: CGRect, band: CGFloat) -> Set<pid_t> {
        Set(windows.filter { window in
            window.layer == 0 && window.alpha > 0.01 && (40..<screen.height / 3).contains(window.bounds.height)
                && window.bounds.minX <= screen.minX + 1 && window.bounds.maxX >= screen.maxX - 1
                // (Lower by as much while the menu bar is down over it.)
                && window.bounds.minY <= screen.minY + 2 * band + 2
        }.map(\.pid))
    }

    /// A video fills the screen, not only the window of what plays: a page in Safari has its toolbar, and a music app shows none. Safari's is known
    /// with the video paused as well. Any other browser is taken to show one, for its video comes up in the window that is there, and nothing tells of it.
    /// `player`: what plays in full screen, if anything does.
    nonisolated static func isVideo(_ apps: Set<String>, withToolbar: Set<String>, player: String?) -> Bool {
        if apps.contains(where: { SystemPlayers.isSafari($0) && !withToolbar.contains($0) }) { return true }
        guard let player, apps.contains(player) else { return false }
        return SystemPlayers.contains(player) && !SystemPlayers.isSafari(player)
    }

    /// The window manager's full-screen backdrop is there: a second screen-sized window of its own
    /// behind the wallpaper-level ones, present only in a full-screen space.
    nonisolated static func isFullscreenSpace(_ windows: [WindowInfo], screen: CGRect) -> Bool {
        windows.filter { $0.owner == windowManager && $0.layer < 0 && covers($0.bounds, screen, top: 0) }.count >= 2
    }

    /// `bounds` spans the screen's width and height, allowing its top to start up to `top` lower.
    nonisolated static func covers(_ bounds: CGRect, _ screen: CGRect, top: CGFloat) -> Bool {
        bounds.minX <= screen.minX + 1 && bounds.maxX >= screen.maxX - 1
            && bounds.minY <= screen.minY + top + 1 && bounds.maxY >= screen.maxY - 1
    }

    nonisolated static func onScreenWindows() -> [WindowInfo] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID)
            as? [[String: Any]] else { return [] }
        return list.compactMap { info in
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let layer = info[kCGWindowLayer as String] as? Int,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict) else { return nil }
            let alpha = info[kCGWindowAlpha as String] as? Double ?? 1
            let owner = info[kCGWindowOwnerName as String] as? String ?? ""
            return WindowInfo(pid: pid, owner: owner, layer: layer, alpha: alpha, bounds: bounds)
        }
    }

    /// Height of the menu-bar band at the top of `screen`: the menu bar itself (29 pt on a 28-pt
    /// notch, measured), never less than the notch plus one point.
    static func menuBarBand(of screen: NSScreen) -> CGFloat {
        let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
        return max(menuBar, screen.safeAreaInsets.top + 1, NSStatusBar.system.thickness)
    }

    /// An `NSScreen` frame (bottom-left origin) in CoreGraphics global coordinates (top-left origin
    /// of the primary display).
    static func cgFrame(of screen: NSScreen) -> CGRect {
        let primaryHeight = NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY
        let frame = screen.frame
        return CGRect(x: frame.minX, y: primaryHeight - frame.maxY, width: frame.width, height: frame.height)
    }
}
