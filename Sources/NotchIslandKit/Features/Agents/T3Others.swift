import AppKit
import Observation

/// The other machines this Mac's T3 Code is connected to: what runs there is shown without a link of its own, from what T3's app
/// saves of it here (`T3AppFiles`). Only while that app is open, as nobody writes it otherwise.
@Observable final class T3Others {
    struct Machine: Equatable, Identifiable {
        var id, name: String
    }

    private(set) var machines: [Machine] = []
    /// T3's app is open.
    private(set) var isOpen = false

    /// What a machine's threads do now. nil: nothing is known of them any more.
    @ObservationIgnored var changed: (T3Link, [T3Session]?) -> Void = { _, _ in }

    @ObservationIgnored private var isOn = false
    @ObservationIgnored private var known: Set<String> = []
    @ObservationIgnored private var watch: T3AppWatch?
    @ObservationIgnored private var tokens: [any NSObjectProtocol] = []

    /// `known`: the machines heard straight from their servers, this Mac among them.
    func follow(_ on: Bool, known new: Set<String>) {
        guard on != isOn || new != known else { return }
        (isOn, known) = (on, new)
        hear([])
        watch?.stop()
        watch = nil
        lookForApp()
        let center = NSWorkspace.shared.notificationCenter
        guard on != !tokens.isEmpty else { return }
        guard on else {
            tokens.forEach(center.removeObserver)
            tokens = []
            return
        }
        tokens = [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification].map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier == AgentHost.t3Bundle else { return }
                let isLaunched = name == NSWorkspace.didLaunchApplicationNotification
                MainActor.assumeIsolated { self?.appChanged(isOpen: isLaunched) }
            }
        }
    }

    func stop() { follow(false, known: []) }

    private func lookForApp() { appChanged(isOpen: isOn && !NSRunningApplication.runningApplications(withBundleIdentifier: AgentHost.t3Bundle).isEmpty) }

    private func appChanged(isOpen open: Bool) {
        if isOpen != open { isOpen = open }
        guard open != (watch != nil) else { return }
        guard open else {
            watch?.stop()
            watch = nil
            return hear([])
        }
        let watch = T3AppWatch(skipped: known)
        self.watch = watch
        watch.start { [weak self, weak watch] lists in
            Task { @MainActor in
                guard let self, let watch, self.watch === watch else { return }
                self.hear(lists)
            }
        }
    }

    private func hear(_ lists: [T3AppWatch.List]) {
        let new = lists.map { Machine(id: $0.id, name: $0.name) }
        for gone in machines where !new.contains(where: { $0.id == gone.id }) { changed(Self.link(gone), nil) }
        if new != machines {
            machines = new
            Log.agents.notice("t3 app: \(new.count) other machines")
        }
        for list in lists { changed(Self.link(Machine(id: list.id, name: list.name)), list.sessions) }
    }

    private static func link(_ machine: Machine) -> T3Link { T3Link(id: machine.id, name: machine.name, origin: URL(string: "t3code://app")!) }
}

/// Looks at T3's files when T3 has written to them, never by the clock.
nonisolated final class T3AppWatch: @unchecked Sendable {
    struct List: Sendable, Equatable {
        var id, name: String
        var sessions: [T3Session]
    }

    /// T3 writes at the first change and every ten seconds at most: a machine at work is hardly ever silent for this long. One gone to
    /// sleep, or out of reach, is, and T3 does not write that down.
    static let silence: TimeInterval = 20 * 60
    /// The same of one that waits for what it left running: a long command says nothing until it is done (Dec 26: a build on the user's PC, silent
    /// for over ten minutes, and the notch showed nothing at all).
    static let longSilence: TimeInterval = 3 * 3600
    /// Seconds writes are gathered for before a look.
    private static let pause = 0.3
    private static let queue = DispatchQueue(label: "com.davidvarga.notchisland.t3app", qos: .utility)

    private var files: T3AppFiles
    private var tell: @Sendable ([List]) -> Void = { _ in }
    private var machines: [String: (shell: T3Shell, heard: Date)] = [:], names: [String: String] = [:]
    private var told: [List] = []
    private var folder: (any DispatchSourceFileSystemObject)?, log: (url: URL, source: any DispatchSourceFileSystemObject)?
    private var isDue = false, isStopped = false, round = 0

    init(folder: URL = T3AppFiles.folder, skipped: Set<String>) {
        files = T3AppFiles(folder: folder)
        files.skipped = skipped
    }

    /// `tell`: every machine and what goes on there, on a queue of its own.
    func start(_ tell: @escaping @Sendable ([List]) -> Void) {
        Self.queue.async { [self] in
            self.tell = tell
            begin(tries: 6)
        }
    }

    func stop() {
        Self.queue.async { [self] in
            isStopped = true
            folder?.cancel()
            log?.source.cancel()
            (folder, log) = (nil, nil)
        }
    }

    private func begin(tries: Int) {
        guard !isStopped else { return }
        // (The first time T3 is ever opened, the folder comes a little later.)
        guard let source = source(files.files, [.write, .delete, .rename]) else {
            if tries > 0 { Self.queue.asyncAfter(deadline: .now() + 10) { [weak self] in self?.begin(tries: tries - 1) } }
            return
        }
        folder = source
        look()
    }

    private func source(_ url: URL, _ events: DispatchSource.FileSystemEvent) -> (any DispatchSourceFileSystemObject)? {
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return nil }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: events, queue: Self.queue)
        source.setEventHandler { [weak self] in self?.written() }
        source.setCancelHandler { close(fd) }
        source.resume()
        return source
    }

    private func written() {
        guard !isDue, !isStopped else { return }
        isDue = true
        Self.queue.asyncAfter(deadline: .now() + Self.pause) { [weak self] in
            guard let self else { return }
            isDue = false
            look()
        }
    }

    private func look() {
        guard !isStopped else { return }
        let news = files.look()
        // Followed before the next write to it, which is only heard then.
        if log?.url != files.written {
            log?.source.cancel()
            log = files.written.flatMap { url in source(url, [.write, .extend]).map { (url, $0) } }
            if log != nil { written() }
        }
        take(news, now: Date())
    }

    private func take(_ news: T3AppFiles.News?, now: Date) {
        guard let news else {
            machines = [:]
            return report(now: now)
        }
        for machine in machines.keys where news.gone.contains(machine) || news.isWhole && news.lists[machine] == nil { machines[machine] = nil }
        names.merge(news.names) { $1 }
        // Its settings, written anew every few minutes: a word of the machine as well.
        if !news.isWhole { for machine in news.names.keys { machines[machine]?.heard = now } }
        for (machine, list) in news.lists {
            var shell = T3Shell()
            _ = shell.take(["kind": "snapshot", "snapshot": list])
            // The first one found may be from yesterday: it is as old as the last thing that happened in it.
            let last = (list["threads"] as? [[String: Any]] ?? []).compactMap { $0["updatedAt"] as? String }.max().flatMap(T3Shell.date) ?? .distantPast
            machines[machine] = (shell, news.isWhole ? max(min(last, now), machines[machine]?.heard ?? .distantPast) : now)
        }
        report(now: now)
    }

    private func report(now: Date) {
        let lists = machines.map { id, machine in
            List(id: id, name: names[id] ?? "", sessions: Self.sessions(machine.shell, heard: machine.heard, now: now))
        }.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
        round += 1
        // When the first of those at work has been silent for too long.
        let ends = lists.flatMap { list in list.sessions.filter { $0.state == .working }.compactMap { session in machines[list.id]?.heard.addingTimeInterval(Self.silence(of: session)) } }
        if let end = ends.min() {
            let round = round
            Self.queue.asyncAfter(wallDeadline: .now() + max(end.timeIntervalSince(now), 0) + 1) { [weak self] in
                guard let self, !isStopped, self.round == round else { return }
                report(now: Date())
            }
        }
        guard lists != told else { return }
        told = lists
        tell(lists)
    }

    static func sessions(_ shell: T3Shell, heard: Date, now: Date) -> [T3Session] {
        shell.sessions(now: now).filter { $0.state != .working || now.timeIntervalSince(heard) < silence(of: $0) }
    }

    private static func silence(of session: T3Session) -> TimeInterval { session.isInBackground ? longSilence : silence }
}
