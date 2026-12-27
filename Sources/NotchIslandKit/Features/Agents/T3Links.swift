import AppKit
import Network
import Observation

/// The T3 Code servers listened to (`AgentSettings.t3Heard`): connected while they are in the settings, and
/// again as soon as the Mac wakes or finds another network.
@Observable final class T3Links {
    private(set) var states: [String: T3Connection.State] = [:]
    /// Why the last link could not be made.
    private(set) var problem: String?
    private(set) var isPairing = false

    /// What a server's threads do now. nil: nothing is known of them any more.
    @ObservationIgnored var changed: (T3Link, [T3Session]?) -> Void = { _, _ in }
    /// A server does not know the app any more.
    @ObservationIgnored var refused: (T3Link) -> Void = { _ in }

    @ObservationIgnored private var links: [T3Link] = []
    @ObservationIgnored private var tasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var monitor: NWPathMonitor?
    @ObservationIgnored private var tokens: [any NSObjectProtocol] = []
    /// Not to be asked of the Keychain again just after they were made.
    @ObservationIgnored private var fresh: [String: T3Secret] = [:]

    func follow(_ new: [T3Link]) {
        guard new != links else { return }
        for link in links where !new.contains(link) { end(link) }
        let added = new.filter { !links.contains($0) }
        links = new
        for link in added { begin(link) }
        watch(!new.isEmpty)
    }

    func stop() { follow([]) }

    /// This Mac's own server is heard: what T3 runs here is told of by it, not by the agents' hooks.
    var hearsThisMac: Bool { links.contains { $0.isLocal && states[$0.id] == .on } }

    private func begin(_ link: T3Link) {
        states[link.id] = .connecting
        let known = fresh.removeValue(forKey: link.id)
        tasks[link.id]?.cancel()
        tasks[link.id] = Task(priority: .utility) { [weak self] in
            var secret = known
            if secret == nil { secret = await Self.secret(link.id) }
            guard !Task.isCancelled else { return }
            guard let secret else {
                self?.states[link.id] = .refused
                self?.refused(link)
                return
            }
            await T3Connection(link: link, secret: secret) { [weak self] news in await self?.hear(news, of: link) }.run()
        }
    }

    @concurrent private static func secret(_ id: String) async -> T3Secret? { T3Keychain.read(id) }

    private func end(_ link: T3Link) {
        tasks.removeValue(forKey: link.id)?.cancel()
        states[link.id] = nil
        changed(link, nil)
    }

    private func hear(_ news: T3Connection.News, of link: T3Link) {
        guard links.contains(link), !Task.isCancelled else { return }
        switch news {
        case .state(let state):
            guard states[link.id] != state else { return }
            states[link.id] = state
            Log.agents.notice("t3 \(link.isLocal ? "here" : "elsewhere", privacy: .public): \(String(describing: state), privacy: .public)")
            if state != .on { changed(link, nil) }
            if state == .refused { refused(link) }
        case .sessions(let sessions): changed(link, sessions)
        case .renewed(let secret): Task.detached(priority: .utility) { T3Keychain.write(secret, link.id) }
        }
    }

    // MARK: Awake, or elsewhere

    private func watch(_ on: Bool) {
        guard on != (monitor != nil) else { return }
        let center = NSWorkspace.shared.notificationCenter
        guard on else {
            monitor?.cancel()
            monitor = nil
            tokens.forEach(center.removeObserver)
            tokens = []
            return
        }
        // What was open before the sleep is not open any more, though nothing says so.
        tokens = [center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.again(all: true) }
        }, center.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
            // T3 opened on this Mac: its server is up a few seconds later.
            guard (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier == AgentHost.t3Bundle else { return }
            MainActor.assumeIsolated { self?.againHere() }
        }]
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            Task { @MainActor in self?.again(all: false) }
        }
        monitor.start(queue: .global(qos: .utility))
        self.monitor = monitor
    }

    private func againHere() {
        for link in links where link.isLocal && (states[link.id] == .offline || states[link.id] == .refused) { begin(link) }
    }

    private func again(all: Bool) {
        for link in links where !link.isLocal && (all || states[link.id] == .offline) {
            let state = states[link.id]
            guard state != .refused else { continue }
            begin(link)
            // (What it showed stays until it is heard again.)
            if state == .on { states[link.id] = .on }
        }
    }

    // MARK: Made and taken back

    /// T3 on this Mac, asked for a link by its own tool: agents are switched on.
    func connectThisMac() async -> T3Link? {
        guard !isPairing else { return nil }
        (isPairing, problem) = (true, nil)
        defer { isPairing = false }
        guard let invite = await T3Local.invite() else {
            problem = String(localized: "T3 Code did not let Mac-Notch in. It is tried again as T3 Code opens")
            return nil
        }
        do {
            let (link, secret) = try await T3Connection.pair(invite, isLocal: true)
            guard await Self.keep(secret, link.id) else { problem = String(localized: "T3 Code's key could not be saved in the Keychain"); return nil }
            // Connected anew: the one before it is over.
            if let old = links.first(where: { $0.id == link.id }) { follow(links.filter { $0 != old }) }
            fresh[link.id] = secret
            return link
        } catch {
            problem = switch error as? T3Connection.Failure {
            case .refused: String(localized: "T3 Code did not let Mac-Notch in. It is tried again as T3 Code opens")
            case .unknownVersion: String(localized: "This version of T3 Code is not supported yet")
            case .unreachable, nil: String(localized: "T3 Code could not be reached")
            }
            return nil
        }
    }

    @concurrent private static func keep(_ secret: T3Secret, _ id: String) async -> Bool { T3Keychain.write(secret, id) }

    func forget(_ link: T3Link) {
        fresh[link.id] = nil
        Task.detached(priority: .utility) { T3Keychain.remove(link.id) }
    }
}
