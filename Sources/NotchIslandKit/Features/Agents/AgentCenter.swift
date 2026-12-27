import AppKit
import Observation

/// Coding agents at the notch (Settings ▸ AI Live Activities): Claude Code, Codex, Antigravity and Vibe through their hooks, and what
/// T3 Code runs here and on other machines (`T3Links`, `T3Others`): which work, wait for a permission — which can be given there where the agent
/// takes it — or are done, until their user has been there. And other apps' questions waiting unseen (`WaitingApps`), only led to.
///
/// The rules a permission is given by:
/// - Only the user's click on Allow does it (`click`, from the card's button). No time-out, setting, demo or URL leads there, and
///   what is let go unanswered is answered with nothing.
/// - The card shows all of what is asked (`AgentRequest.parts`), hidden letters by their number.
/// - A button pressed in the moment a question comes up, or takes the place of the one before, does nothing (`calm`): the
///   click was meant for something else.
/// - Claude Code asks in the terminal at the same time. Whichever is answered first counts; when the app is not there, or lets
///   go, the terminal's question is all there is, as without it.
/// - Codex asks by itself only once the hook has ended. So its question is held only while its card or row is in sight, and not at all
///   while the user looks at Codex; let go, Codex asks, and the notch leads there (`handBack`).
///
/// Energy: a socket nobody speaks on costs nothing; there is no timer, and nothing at the notch moves by itself. Off, there is no
/// socket either.
@Observable final class AgentCenter {
    struct Notice: Equatable {
        enum Kind: Equatable { case done, failed, needsUser }
        var kind: Kind
        /// Whose it is; it may be gone from the notch by then.
        var session: AgentSession
        var text: String
        /// How long the turn took.
        var seconds: TimeInterval?
        var host: AgentHost? { session.host }
    }

    /// Seconds after a turn's end in which a tool it used may still be told of, each by a process of its own.
    static let late: TimeInterval = 3
    /// Seconds after a question comes up in which its buttons do nothing.
    static let calm: TimeInterval = 0.6
    /// Seconds one keeps its green dot whose app nobody can be seen coming to.
    static let unattended: TimeInterval = 60

    /// The sessions at work, waiting, and done but not looked at since, the first come first.
    private(set) var sessions: [AgentSession] = [] { didSet { if sessions != oldValue { gather() } } }
    /// Beside the notch: an app's icon once, however many of its agents are about, in the places they had.
    private(set) var marks: [AgentMark] = []
    let t3 = T3Links()
    let t3Others = T3Others()
    /// What waits for the user, the first asked first.
    private(set) var requests: [AgentRequest] = [] { didSet { if requests.map(\.id) != oldValue.map(\.id) { gather() } } }
    /// The last one shown, also while its card closes.
    private(set) var shown: AgentRequest?
    private(set) var notice: Notice?
    /// One that waits for the open panel to close; it stands under its widgets meanwhile (`LiveItem`).
    private(set) var pending: Notice?
    /// The card's height under the notch, for what it shows.
    private(set) var cardHeight: CGFloat = 0
    /// Why the hooks could not be put in or taken out.
    private(set) var problems: [AgentMaker: ClaudeSettingsFile.Failure] = [:]
    private(set) var isListening = false
    /// Made-up agents are shown.
    private(set) var isDemo = false

    /// Whose icons there are, in their places, with the ones that have none just now (`isInSight`).
    @ObservationIgnored private var order: [AgentBrand] = []
    @ObservationIgnored private var hosts: [String: AgentHost] = [:]
    @ObservationIgnored private var connections: [UUID: AgentConnection] = [:]
    /// Where other apps' questions stand.
    @ObservationIgnored private var asking: [UUID: WaitingQuestion] = [:]
    @ObservationIgnored private var appWatch: WaitingApps?
    @ObservationIgnored private var frontTokens: [any NSObjectProtocol] = []
    @ObservationIgnored private var watches: [String: any DispatchSourceProcess] = [:]
    @ObservationIgnored private var said: Set<UUID> = []
    @ObservationIgnored private var antigravity: [String: AntigravityWatch] = [:]
    @ObservationIgnored private var vibe: [String: VibeWatch] = [:]
    /// Chats of Claude's app that are done and not looked at: their files, which tell when they are.
    @ObservationIgnored private var chats: [String: (file: URL, source: any DispatchSourceFileSystemObject)] = [:]
    /// What T3's servers said last, and what of it has been told of or closed here.
    @ObservationIgnored private var threads: [String: (link: T3Link, sessions: [T3Session])] = [:]
    @ObservationIgnored private var toldThreads: Set<String> = []
    /// When each session heard of last stopped working (nil: not since).
    @ObservationIgnored private var ends: [String: Date?] = [:]
    /// What each session's agents wait for the user with, besides the questions held here: it stays yellow until that agent goes on.
    @ObservationIgnored private var waits: [String: [Wait]] = [:]
    /// Ended, with agents of their own still at work.
    @ObservationIgnored private var goingOn: Set<String> = []
    @ObservationIgnored private var heard: [String: Date] = [:]
    @ObservationIgnored private var showing: (request: UUID?, until: Date)?
    @ObservationIgnored private var calmUntil = Date.distantPast
    /// (Inside for the tests.)
    @ObservationIgnored var settings = AgentSettings()
    @ObservationIgnored private var socket: AgentSocket?
    @ObservationIgnored private let clock: () -> Date
    @ObservationIgnored var hooks = Hooks()

    private struct Wait: Equatable {
        /// nil: the one the user talks to.
        var agent: String?
        /// The tool that waits; nil: it did not say.
        var signature: String?
        var since: Date
    }

    /// What it needs of the island.
    struct Hooks {
        /// Something may come up now: nothing else is up or open, and someone is there to see it.
        var isFree: () -> Bool = { false }
        var isInFront: (AgentHost) -> Bool = { $0.isInFront }
        /// It has a full-screen window on the notch's screen while the app in front is on another.
        var isFullscreen: (AgentHost) -> Bool = { _ in false }
        var host: (pid_t, String) -> AgentHost? = { AgentHost(process: $0, bundle: $1) }
        var t3Host: () -> AgentHost? = { AgentHost.t3 }
        /// An app that runs, by its bundle.
        var app: (String) -> AgentHost? = { AgentHost(process: 0, bundle: $0) }
        /// The chat of Claude's app a session runs in.
        var chat: @Sendable (String) async -> ClaudeChats.Chat? = { session in await Task.detached(priority: .utility) { ClaudeChats.find(session) }.value }
        /// Seconds the green dot is seen of one that was looked at as it ended.
        var glance: TimeInterval = 8
        var isUp: (BannerKind) -> Bool = { _ in false }
        var isCardOpen: () -> Bool = { false }
        /// The open panel, where what waits first has a row that leads to its card (`LiveItem`).
        var isRowOpen: () -> Bool = { false }
        var post: (BannerKind, TimeInterval) -> Void = { _, _ in }
        var dismiss: (BannerKind) -> Void = { _ in }
        /// A question begins to wait beside the notch; none waits any more.
        var waitingBegins: () -> Void = {}
        var waitingEnded: () -> Void = {}
        /// The app itself, not a test nor a copy under another name: those put nothing into anybody's settings by themselves.
        var isTheApp: () -> Bool = { Bundle.main.bundleIdentifier == "com.davidvarga.notchisland" }
        /// An agent's settings, and the program its hooks start.
        var file: (AgentMaker) -> ClaudeSettingsFile = { ClaudeSettingsFile.user($0) }
        var helper = ClaudeSettingsFile.helper
    }

    init(now: @escaping () -> Date = { Date() }) {
        clock = now
        t3.changed = { [weak self] in self?.take($0, $1) }
        t3Others.changed = { [weak self] in self?.take($0, $1) }
        t3.refused = { [weak self] in self?.refused($0) }
    }

    /// The one the card shows.
    var request: AgentRequest? { requests.first }
    var isWaiting: Bool { !requests.isEmpty }
    /// At work, or waiting for its user to go on.
    var working: [AgentSession] { sessions.filter { !$0.state.isOver } }
    var isWorking: Bool { !working.isEmpty }
    /// Agents stand beside the notch, unless something more pressing does.
    var isShown: Bool { !marks.isEmpty }

    /// What stands beside the notch now: every app there is a place for, or the one that needs its user most.
    var standing: (shown: [AgentMark], rest: Int) { AgentMark.fitted(marks, most: isDemo || settings.showsSeveral ? AgentMark.most : 1) }
    /// How many places they take beside the notch.
    var places: Int { max(standing.shown.count + (standing.rest > 0 ? 1 : 0), 1) }
    /// The same outside what goes on there (the music, a timer); 0: that has the notch to itself.
    var placesBeside: Int { (isDemo || settings.besideMusic) && isShown ? places : 0 }

    private func gather() {
        watchFront()
        var all: [(AgentBrand, AgentSession.State)] = [], known: Set<String> = []
        for request in requests where known.insert(request.session).inserted && !isInSight(hosts[request.session]) { all.append((brand(of: request), .asks)) }
        if isDemo || settings.showsWorking {
            all += sessions.filter { !known.contains($0.id) && (isDemo || settings.showsBusy || $0.state != .working) && !isInSight($0.host) }.map { ($0.brand, $0.state) }
        }
        // In the order they came, also over a visit to one's app: its icon comes back to the place it had.
        let present = requests.map(brand) + sessions.map(\.brand)
        order = order.filter(present.contains)
        for brand in present where !order.contains(brand) { order.append(brand) }
        let new = AgentMark.gathered(all, after: order.map { AgentMark(brand: $0, state: .working) })
        guard new != marks else { return }
        marks = new
        // (Whose and how, never what about.)
        if !isDemo { Log.agents.notice("agents: \(new.isEmpty ? "none" : new.map { "\($0.brand.key) \($0.state) x\($0.count)" }.joined(separator: ", "), privacy: .public)") }
    }

    /// Its user is in its app, or has it in full screen: it is seen there, and has no icon beside the notch until they are elsewhere (asked for,
    /// Dec 26), as the music of a player in full screen has none.
    private func isInSight(_ host: AgentHost?) -> Bool {
        guard !isDemo, let host else { return false }
        return hooks.isInFront(host) || hooks.isFullscreen(host)
    }

    func brand(of request: AgentRequest) -> AgentBrand {
        if let session = sessions.first(where: { $0.id == request.session }) { return session.brand }
        if let maker = AgentMaker.allCases.first(where: { $0.name == request.asker }) { return AgentBrand(maker) }
        return .app(hosts[request.session]?.pid ?? 0)
    }

    func session(of request: AgentRequest) -> AgentSession? { sessions.first { $0.id == request.session } }

    func host(of request: AgentRequest) -> AgentHost? { hosts[request.session] }

    // MARK: What the agents say

    /// `connection`: where an answer goes; `process`: the agent's own.
    func receive(_ event: AgentEvent, process: pid_t = 0, bundle: String = "", connection: AgentConnection? = nil) {
        // Made-up agents are shown: the real ones ask in their terminal meanwhile.
        guard !isDemo else { connection?.answer(.leave); return }
        if event.isUnkept, isSideTalk(event) { return }
        if process > 1 { watch(event.session, process: process, bundle: bundle) }
        // Switched off by itself: it is as if it were not heard, and asks where it runs.
        guard !settings.isQuiet(hosts[event.session]?.bundle == AgentHost.t3Bundle ? .t3 : AgentBrand(event.maker)) else { connection?.answer(.leave); return }
        // Asked anew, or gone on: what was handed back to it is over.
        if case .began = event.kind { withdraw(handedBack(event.session)) }
        // T3 tells of what it runs here itself, with more to say. A permission is still given here.
        let isT3s = t3.hearsThisMac && hosts[event.session]?.bundle == AgentHost.t3Bundle
        if !isT3s { note(event) }
        heard[event.session] = clock()
        switch event.kind {
        case .began: if !isT3s { begin(event) }
        case .asks(let request):
            if !isT3s {
                if !working.contains(where: { $0.id == event.session }) { begin(event) }
                wait(event, request.signature)
            }
            guard settings.asksHere else { connection?.answer(.leave); return }
            let host = hosts[event.session]
            // One who looks at Codex is asked there, at once; so is one who looks at Claude's app, where only it takes the answer.
            if request.holdsAsker || request.kind == .elsewhere, let host, hooks.isInFront(host) { connection?.answer(.leave); return }
            if let connection { connections[request.id] = connection }
            // The app's own notification of the same, and T3's word of it.
            if let host { withdraw(asking.values.filter { $0.pid == host.pid && $0.origin != .window }.map(\.id)) }
            if isT3s { withdraw(requests.filter { Self.isHere($0.session, threads) }.map(\.id)) }
            add(request)
        case .waits(let signature):
            guard !isT3s else { return }
            if !working.contains(where: { $0.id == event.session }) { takeUp(event) }
            wait(event, signature)
        case .used(let signature):
            if !isT3s { takeUp(event) }
            if let match = requests.first(where: { $0.session == event.session && $0.agent == event.agent && $0.signature == signature }) { withdraw([match.id]) }
            // That agent has gone on, unless what ended now was begun before it asked: another tool, used at the same time.
            let began = event.took.map { clock().addingTimeInterval(-$0) }
            goOn(event.session) { $0.agent == event.agent && ($0.signature == signature || began.map { [since = $0.since] began in began >= since } ?? true) }
        case .goesOn:
            withdraw(requests.filter { $0.session == event.session && $0.kind == .elsewhere }.map(\.id))
            goOn(event.session) { _ in true }
        case .done(let text, let goesOn):
            withdraw(own(event.session))
            guard !goesOn else {
                goingOn.insert(event.session)
                return goOn(event.session) { $0.agent == nil }
            }
            if !isT3s { finish(event, .done, text) }
        case .failed(let text):
            withdraw(own(event.session))
            if !isT3s { finish(event, .failed, text) }
        case .interrupted:
            withdraw(own(event.session))
            end(event.session)
        case .closed: gone(event.session)
        case .needsUser:
            // Also said of what is asked here already.
            guard !isT3s, !requests.contains(where: { $0.session == event.session }) else { return }
            takeUp(event)
            wait(event, nil)
            if let folder = event.transcript { vibe[event.session]?.asked(in: folder) }
            if settings.asksHere { announce(Notice(kind: .needsUser, session: session(event), text: String(localized: "\(event.asker) is waiting for an answer"))) }
        }
    }

    /// Codex's talk with itself is no work of the user's: the finished one had a second agent at work beside it for some seconds (Dec 26). Only
    /// what it asks permission for is shown, until it goes on or ends; it is never "done".
    private func isSideTalk(_ event: AgentEvent) -> Bool {
        if case .asks = event.kind { return false }
        let asks = requests.contains { $0.session == event.session }
        guard asks || sessions.contains(where: { $0.id == event.session }) else { return true }
        switch event.kind {
        case .done, .failed, .interrupted, .closed: break
        default: if asks { return false }
        }
        withdraw(requests.filter { $0.session == event.session }.map(\.id))
        end(event.session)
        return true
    }

    private func wait(_ event: AgentEvent, _ signature: String?) {
        guard sessions.contains(where: { $0.id == event.session }) else { return }
        waits[event.session, default: []].append(Wait(agent: event.agent, signature: signature, since: clock()))
        change(event.session) { $0.state = .asks }
    }

    /// What it waited for is answered; at work again once nothing of it waits any more.
    private func goOn(_ session: String, _ answered: (Wait) -> Bool) {
        waits[session]?.removeAll(where: answered)
        guard waits[session]?.isEmpty ?? true, !requests.contains(where: { $0.session == session }) else { return }
        waits[session] = nil
        change(session) { if $0.state == .asks { $0.state = .working } }
    }

    /// What the session's agent asks by itself since its card went.
    private func handedBack(_ session: String) -> [UUID] { requests.filter { $0.session == session && $0.kind == .elsewhere }.map(\.id) }

    /// The questions of the agent the user talks to; those of the agents it sent out stay until they are answered.
    private func own(_ session: String) -> [UUID] { requests.filter { $0.session == session && $0.agent == nil }.map(\.id) }

    private func change(_ id: String, _ change: (inout AgentSession) -> Void) {
        guard let at = sessions.firstIndex(where: { $0.id == id }) else { return }
        var session = sessions[at]
        change(&session)
        if session != sessions[at] { sessions[at] = session }
    }

    /// What the event says of its session besides what happened: its name, and what it said.
    private func note(_ event: AgentEvent) {
        change(event.session) { session in
            if let title = event.title { session.title = title }
            if event.agent == nil, let said = event.said?.nonEmpty { session.said = said }
        }
    }

    private func session(_ event: AgentEvent) -> AgentSession {
        if let session = sessions.first(where: { $0.id == event.session }) { return session }
        let host = hosts[event.session], isInT3 = host?.bundle == AgentHost.t3Bundle
        return AgentSession(id: event.session, project: event.project, title: event.title ?? event.asked?.nonEmpty, said: event.said, since: clock(), host: host,
                            brand: isInT3 ? .t3 : AgentBrand(event.maker), mind: isInT3 ? AgentMind.name(model: "", provider: event.maker.rawValue) : nil,
                            machine: isInT3 ? AgentHost.thisMac : nil)
    }

    /// In the place it had, or after the others.
    private func put(_ session: AgentSession) {
        if let at = sessions.firstIndex(where: { $0.id == session.id }) { sessions[at] = session } else { sessions.append(session) }
    }

    private func begin(_ event: AgentEvent) {
        var session = session(event)
        // Without a name it goes by what it was asked last.
        if let title = event.title ?? event.asked?.nonEmpty { session.title = title }
        (session.project, session.host, session.state, session.since, session.ended, session.said) = (event.project, hosts[event.session], .working, clock(), nil, nil)
        ends[event.session] = .some(nil)
        waits[event.session] = nil
        goingOn.remove(event.session)
        unfollow(chat: event.session)
        put(session)
        if event.maker == .antigravity { followAntigravity(event) }
        if event.maker == .vibe { followVibe(event) }
    }

    /// At work without having been asked just now: the app was started meanwhile, or the agent went on by itself (something it
    /// had left running came to its end).
    private func takeUp(_ event: AgentEvent) {
        guard !working.contains(where: { $0.id == event.session }) else { return }
        if let end = ends[event.session] {
            guard let end, clock().timeIntervalSince(end) > Self.late else { return }
            begin(event)
        } else {
            begin(event)
            change(event.session) { $0.since = nil }
        }
    }

    private func finish(_ event: AgentEvent, _ state: AgentSession.State, _ text: String) {
        var session = session(event)
        let wasAtWork = working.contains { $0.id == event.session }
        (session.state, session.ended, session.host) = (state, clock(), hosts[event.session])
        let words = text.nonEmpty ?? event.said?.nonEmpty ?? session.said
        session.said = words
        let notice = Notice(kind: state == .failed ? .failed : .done, session: session, text: words ?? "",
                            seconds: wasAtWork && state == .done ? session.since.map { clock().timeIntervalSince($0) } : nil)
        // (By the very moment told below: read from the clock a second time it was another one, and in Claude's app nothing was ever green.)
        over(session.id, at: session.ended)
        put(session)
        // Nobody can be seen coming to one whose app is not known.
        guard let host = session.host else {
            fade(session, after: Self.unattended)
            return announce(notice)
        }
        guard host.bundle == ClaudeChats.bundle else {
            if hooks.isInFront(host) { fade(session, after: hooks.glance) }
            return announce(notice)
        }
        // In Claude's app it is the chat that is looked at, not the app.
        let chat = hooks.chat
        Task { [weak self] in
            let found = await chat(session.id)
            guard let self, self.socket != nil || self.model == nil, self.ends[session.id] == .some(session.ended), !self.isDemo else { return }
            if let title = found?.title { session.title = title }
            let isSeen = self.hooks.isInFront(host) && found?.isOnScreen != false
            if self.sessions.contains(where: { $0.id == session.id && $0.ended == session.ended }) {
                self.put(session)
                if isSeen { self.fade(session, after: self.hooks.glance) } else if let found { self.follow(chat: found.file, of: session.id) }
            }
            self.announce(Notice(kind: notice.kind, session: session, text: notice.text, seconds: notice.seconds), isSeen: isSeen)
        }
    }

    /// One that was looked at as it ended has its green dot for a moment all the same: without it, it was as if it had only gone.
    private func fade(_ session: AgentSession, after seconds: TimeInterval) {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, self.sessions.contains(where: { $0.id == session.id && $0.ended == session.ended }) else { return }
            self.seen(session.id)
        }
    }

    private func over(_ session: String, at end: Date? = nil) {
        ends[session] = .some(end ?? clock())
        waits[session] = nil
        goingOn.remove(session)
        antigravity.removeValue(forKey: session)?.stop()
        vibe.removeValue(forKey: session)?.stop()
        unfollow(chat: session)
    }

    private func end(_ session: String) {
        over(session)
        sessions.removeAll { $0.id == session }
    }

    /// Its app, and its end: Claude Code closed or crashed says nothing itself.
    private func watch(_ session: String, process: pid_t, bundle: String) {
        guard watches[session] == nil else { return }
        hosts[session] = hooks.host(process, bundle)
        guard kill(process, 0) == 0 else { return }
        let source = DispatchSource.makeProcessSource(identifier: process, eventMask: .exit, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.gone(session) } }
        watches[session] = source
        source.resume()
    }

    private func gone(_ session: String) {
        watches.removeValue(forKey: session)?.cancel()
        withdraw(requests.filter { $0.session == session }.map(\.id))
        // What it was asked is done all the same (Claude's app ends an agent that has nothing to do).
        if sessions.first(where: { $0.id == session })?.state.isOver != true { end(session) }
        hosts[session] = nil
        ends[session] = nil
        waits[session] = nil
        goingOn.remove(session)
        heard[session] = nil
    }

    private func followAntigravity(_ event: AgentEvent) {
        guard antigravity[event.session] == nil, let path = event.transcript.flatMap({ AntigravityWatch.record(transcript: $0, conversation: event.session) }) else { return }
        antigravity[event.session] = AntigravityWatch(path: path) { [weak self] waits in
            Task { @MainActor in
                guard let self, self.antigravity[event.session] != nil else { return }
                var asks = event
                asks.kind = waits ? .needsUser : .goesOn
                self.receive(asks)
            }
        }
    }

    /// Each turn by itself: what is written down of it has to be younger than its beginning.
    private func followVibe(_ event: AgentEvent) {
        vibe.removeValue(forKey: event.session)?.stop()
        // (Beside the one the event is of, which may be of an agent it sent out.)
        guard let folder = event.transcript.map({ URL(filePath: $0).deletingLastPathComponent().appending(path: event.session).path }) else { return }
        vibe[event.session] = VibeWatch(folder: folder) { [weak self] watch, sign in
            Task { @MainActor in
                guard let self, self.vibe[event.session] === watch else { return }
                var event = event
                (event.kind, event.agent) = (sign == .stopped ? .interrupted : .goesOn, nil)
                self.receive(event)
            }
        }
    }

    // MARK: Looked at

    /// Its user has been where it runs, or has closed it here.
    func seen(_ id: String) {
        unfollow(chat: id)
        if let session = sessions.first(where: { $0.id == id && $0.state.isOver }) {
            if pending?.session.id == id { pending = nil }
            toldThreads.insert(id + " \(session.ended ?? .distantPast)")
            sessions.removeAll { $0.id == id }
        }
    }

    private func follow(chat file: URL, of session: String) {
        unfollow(chat: session)
        let fd = Darwin.open(file.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .delete, .rename], queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.changed(chat: session) } }
        source.setCancelHandler { close(fd) }
        chats[session] = (file, source)
        source.resume()
    }

    private func unfollow(chat session: String) { chats.removeValue(forKey: session)?.source.cancel() }

    /// Its file was written: the chat may have been come to.
    private func changed(chat session: String) {
        guard let file = chats[session]?.file else { return }
        unfollow(chat: session)
        Task { [weak self] in
            // (It is written as a whole and put in the old one's place.)
            try? await Task.sleep(for: .seconds(0.4))
            let chat = await Task.detached(priority: .utility) { ClaudeChats.read(file)?.chat }.value
            guard let self, let ended = self.sessions.first(where: { $0.id == session })?.ended else { return }
            if let opened = chat?.opened, opened > ended { self.seen(session) } else { self.follow(chat: file, of: session) }
        }
    }

    // MARK: T3 Code

    private static func id(_ link: T3Link, _ thread: String) -> String { "t3 \(link.id) \(thread)" }

    /// A session of this Mac's own T3.
    private static func isHere(_ session: String, _ threads: [String: (link: T3Link, sessions: [T3Session])]) -> Bool {
        threads.values.contains { $0.link.isLocal && session.hasPrefix(id($0.link, "")) }
    }

    /// What a server's threads do now; nil: it is not heard any more. The green ones go as T3 says they were looked at, on
    /// whichever machine that was.
    func take(_ link: T3Link, _ new: [T3Session]?) {
        let before = threads[link.id]?.sessions
        // Not heard for a while: what still waits here comes again with the next word of it; what was closed does not.
        if new == nil { toldThreads.subtract(requests.filter { $0.session.hasPrefix(Self.id(link, "")) }.map(\.signature)) }
        threads[link.id] = new.map { (link, $0) }
        guard !isDemo else { return }
        let prefix = Self.id(link, ""), host = new?.isEmpty == false ? hooks.t3Host() : nil
        let shown = (new ?? []).filter { thread in
            let id = Self.id(link, thread.thread), isOver = thread.state == .done || thread.state == .failed
            if isOver, toldThreads.contains(id + " \(thread.ended ?? .distantPast)") { return false }
            // The one that was open in T3 as it ended: only where it was seen at work here, not every one of the last day.
            return !thread.wasOpen || before?.contains { $0.thread == thread.thread && ($0.state == .working || $0.state == .asks) } == true
                || sessions.contains { $0.id == id && (thread.state == .asks || $0.ended == thread.ended) }
        }
        var all = sessions.filter { !$0.id.hasPrefix(prefix) }
        var told: [Notice] = []
        for thread in shown {
            let session = AgentSession(id: Self.id(link, thread.thread), project: thread.project, title: thread.title.nonEmpty, said: thread.said, state: AgentSession.State(thread.state),
                                       since: thread.since, ended: thread.ended, host: host, brand: .t3, mind: AgentMind.names(thread),
                                       errand: thread.isLeftToThem && thread.helpers.count == 1 ? thread.helpers[0].errand : nil,
                                       machine: link.isLocal ? AgentHost.thisMac : link.name.nonEmpty, wasOpen: thread.wasOpen)
            all.append(session)
            hosts[session.id] = host
            guard session.state.isOver, let was = before?.first(where: { $0.thread == thread.thread }), was.state == .working || was.state == .asks else { continue }
            if thread.wasOpen, let host, hooks.isInFront(host) { fade(session, after: hooks.glance) }
            told.append(Notice(kind: session.state == .failed ? .failed : .done, session: session, text: thread.said ?? "", seconds: zip(thread.ended, thread.since).map { $0.timeIntervalSince($1) }))
        }
        // In the places they had.
        let order = Dictionary(sessions.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        all = all.enumerated().sorted { (order[$0.element.id] ?? .max, $0.offset) < (order[$1.element.id] ?? .max, $1.offset) }.map(\.element)
        if all != sessions { sessions = all }
        for id in hosts.keys where id.hasPrefix(prefix) && !all.contains(where: { $0.id == id }) { hosts[id] = nil }

        let questions = shown.compactMap { thread in thread.question.map { (thread, $0) } }
        withdraw(requests.filter { request in request.session.hasPrefix(prefix) && !questions.contains { $0.1.id == request.signature } }.map(\.id))
        for (thread, question) in questions where settings.asksHere && toldThreads.insert(question.id).inserted {
            // An agent's own hook has brought it already, and there it can be allowed.
            if link.isLocal, requests.contains(where: { hosts[$0.session]?.bundle == AgentHost.t3Bundle && !$0.session.hasPrefix(prefix) }) { continue }
            if let host, hooks.isInFront(host) { continue }
            add(AgentRequest(thread, question, session: Self.id(link, thread.thread), machine: link.isLocal ? nil : link.name))
        }
        for notice in told { announce(notice) }
        if toldThreads.count > 2000 { toldThreads = [] }
    }

    /// To where it works, from its row on the card.
    func open(_ session: AgentSession) { if !isDemo { session.host?.open() } }

    // MARK: Questions

    private func add(_ request: AgentRequest) {
        if requests.isEmpty { hooks.waitingBegins() }
        // One told of and left waiting does not keep a new one untold: the new one comes before it. Never under a card that is
        // seen, whose buttons would then mean something else.
        let comesFirst = requests.first.map { said.contains($0.id) && !hooks.isUp(.agentRequest) && !hooks.isCardOpen() } ?? true
        requests.insert(request, at: comesFirst ? 0 : requests.count)
        if comesFirst { currentChanged() }
        Log.agents.info("agent question: \(self.requests.count) waiting")
        present()
        handBack()
    }

    /// A question that keeps its asker from asking (Codex) is held only while its card is seen; then the asker asks, and what
    /// is here leads there. Nothing is answered by it.
    private func handBack() {
        guard !isDemo else { return }
        let isSeen = hooks.isUp(.agentRequest) || hooks.isCardOpen() || hooks.isRowOpen()
        for at in requests.indices where requests[at].holdsAsker && !(isSeen && at == 0) { letGo(at) }
    }

    private func letGo(_ at: Int) {
        requests[at].holdsAsker = false
        if requests[at].kind == .permission { requests[at].kind = .elsewhere }
        connections.removeValue(forKey: requests[at].id)?.answer(.leave)
        if at == 0 { currentChanged() }
    }

    // MARK: Other apps

    /// Seconds a notification's question is told of at most: nothing says that it was answered elsewhere.
    static let longestNotification: TimeInterval = 600
    static let mostOfApps = 5

    func appAsks(_ question: WaitingQuestion) {
        guard !isDemo, asking.count < Self.mostOfApps else { return }
        if case .notification = question.origin {
            // Of what an agent there asks here already.
            guard !requests.contains(where: { hosts[$0.session]?.pid == question.pid }) else { return }
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(Self.longestNotification))
                self?.withdraw([question.id])
            }
        }
        asking[question.id] = question
        hosts[WaitingQuestion.session(question.pid)] = AgentHost(pid: question.pid, name: question.app == "macOS" ? "" : question.app)
        add(question.request)
    }

    /// An app come to the front has its user there: its own questions are seen.
    func cameToFront(_ pid: pid_t) {
        for session in sessions where isSeenInFront(session) && session.host?.pid == pid {
            guard session.host?.bundle == ClaudeChats.bundle else { seen(session.id); continue }
            // The app is; is the chat?
            let chat = hooks.chat
            Task { [weak self] in
                let found = await chat(session.id)
                guard let self, self.sessions.contains(session), found?.isOnScreen != false, session.host.map(self.hooks.isInFront) == true else { return }
                self.seen(session.id)
            }
        }
        withdraw(requests.filter { ($0.kind == .elsewhere || $0.holdsAsker) && hosts[$0.session]?.pid == pid }.map(\.id))
        // The icons of the app that was left come back, those of this one go.
        gather()
    }

    /// Its app come to the front may show it. Of its threads T3 itself says which were opened, but for the one that was open all along.
    private func isSeenInFront(_ session: AgentSession) -> Bool { session.state.isOver && (session.wasOpen || !session.id.hasPrefix("t3 ")) }

    /// Which app is in front matters as long as there is an agent or a question (`isInSight`, `cameToFront`).
    private func watchFront() {
        let isNeeded = !isDemo && !(requests.isEmpty && sessions.isEmpty)
        guard isNeeded != !frontTokens.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        guard isNeeded else {
            frontTokens.forEach(center.removeObserver)
            frontTokens = []
            return
        }
        func observe(_ name: Notification.Name, _ act: @escaping @MainActor @Sendable (AgentCenter, pid_t) -> Void) -> any NSObjectProtocol {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let pid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
                MainActor.assumeIsolated { if let self, let pid { act(self, pid) } }
            }
        }
        frontTokens = [observe(NSWorkspace.didActivateApplicationNotification) { $0.cameToFront($1) },
                       // Closed: there is nothing left to go to.
                       observe(NSWorkspace.didTerminateApplicationNotification) { center, pid in
                           for session in center.sessions where session.state.isOver && session.host?.pid == pid { center.seen(session.id) }
                       }]
    }

    // MARK: Answers

    /// Answered elsewhere, or its asker gone.
    func withdraw(_ ids: [UUID]) {
        guard !ids.isEmpty, requests.contains(where: { ids.contains($0.id) }) else { return }
        for id in ids { settle(id, .leave) }
        afterSettling()
    }

    /// The helper at the other end is gone (`AgentSocket`'s word).
    func ended(_ connection: AgentConnection) {
        guard let id = connections.first(where: { $0.value === connection })?.key else { return }
        // Codex has waited as long as it does and asks by itself now; that it ended is told of apart (`gone`, `interrupted`).
        if let at = requests.firstIndex(where: { $0.id == id && $0.holdsAsker }) { return letGo(at) }
        withdraw([id])
    }

    /// The only way to a yes: Allow or Deny pressed on the card that shows this very question. False: too soon, or not the
    /// one shown.
    @discardableResult func click(_ answer: AgentConnection.Answer, on request: AgentRequest) -> Bool {
        guard request.id == self.request?.id, answer == .leave || (request.kind == .permission && clock() >= calmUntil) else { return false }
        Log.agents.info("agent question answered by a click: \(String(describing: answer), privacy: .public)")
        settle(request.id, answer)
        if answer != .leave { goOn(request.session) { $0.agent == request.agent && $0.signature == request.signature } }
        afterSettling()
        return true
    }

    /// Where the agent runs, to answer it there.
    func answerThere(_ request: AgentRequest) {
        let host = host(of: request), place = asking[request.id]
        guard click(.leave, on: request), !isDemo else { return }
        host?.open()
        if let place { appWatch?.open(place) }
    }

    /// The card has come in sight, or shows another question.
    func cardShown() { calmUntil = clock().addingTimeInterval(Self.calm) }

    private func settle(_ id: UUID, _ answer: AgentConnection.Answer) {
        connections.removeValue(forKey: id)?.answer(answer)
        if let place = asking.removeValue(forKey: id), !asking.values.contains(where: { $0.pid == place.pid }) { hosts[WaitingQuestion.session(place.pid)] = nil }
        requests.removeAll { $0.id == id }
        said.remove(id)
    }

    private func afterSettling() {
        guard shown?.id != request?.id || request == nil else { return }
        guard request != nil else {
            showing = nil
            if hooks.isUp(.agentRequest) { hooks.dismiss(.agentRequest) }
            hooks.waitingEnded()
            present()
            return
        }
        currentChanged()
        present()
    }

    private func currentChanged() {
        shown = request
        cardHeight = request.map(AgentCardMetrics.height) ?? 0
        cardShown()
    }

    // MARK: Notices

    private func announce(_ new: Notice, isSeen: Bool? = nil) {
        // One who looks at it sees it there.
        guard isDemo || !settings.isQuiet(new.session.brand) else { return }
        guard isDemo || !(isSeen ?? new.host.map(hooks.isInFront) ?? false), new.kind == .needsUser || isDemo || settings.saysDone else { return }
        pending = new
        present()
    }

    func open(_ notice: Notice) {
        if pending == notice { pending = nil }
        hooks.dismiss(.agentNotice)
        if !isDemo { notice.host?.open() }
    }

    private func present() {
        if let request {
            guard !said.contains(request.id) else { return }
            if hooks.isCardOpen() { said.insert(request.id); return }
            guard hooks.isUp(.agentRequest) || hooks.isUp(.agentNotice) || hooks.isFree() else { return }
            said.insert(request.id)
            let seconds = isDemo ? AgentSettings.durations.upperBound : asking[request.id] == nil ? settings.duration : settings.appsDuration
            showing = (request.id, clock().addingTimeInterval(seconds))
            cardShown()
            hooks.post(.agentRequest, seconds)
        } else if let pending, hooks.isFree() || hooks.isUp(.agentNotice) {
            self.pending = nil
            notice = pending
            showing = (nil, clock().addingTimeInterval(Self.noticeDuration))
            hooks.post(.agentNotice, Self.noticeDuration)
        }
    }

    static let noticeDuration: TimeInterval = 5

    /// The island shows something else now: what waits may come; a question another notice took the place of comes again.
    func islandChanged() {
        if let showing, !hooks.isUp(.agentRequest), !hooks.isUp(.agentNotice) {
            self.showing = nil
            if let id = showing.request, !hooks.isCardOpen(), showing.until.timeIntervalSince(clock()) > 1.5 { said.remove(id) }
        }
        present()
        handBack()
        if hooks.isRowOpen() { checkQuiet() }
    }

    func bannerExpired() {
        showing = nil
        handBack()
    }

    /// Woken, unlocked, or out of a full-screen video.
    func returned() {
        present()
        connect()
    }

    // MARK: The switches

    /// Turned by the user. On, every agent on this Mac is connected at once, also one that was taken out by hand, and the others as soon as they
    /// are here. Off, the hooks leave them all; where they could not be taken out, that is tried again as the app starts.
    func turn(_ on: Bool) {
        guard let model else { return }
        t3GaveUp = false
        model.preferences.agents.isOn = on
        if on { (model.preferences.agents.takenOut, model.preferences.agents.t3TakenOut) = ([], false) }
        for maker in AgentMaker.allCases { connect(maker, byHand: true) }
        if on { connectT3(byHand: true) }
    }

    /// Connected again though its user took it out by hand: Settings' button beside it.
    func putBack(_ maker: AgentMaker) {
        model?.preferences.agents.takenOut.remove(maker)
        connect(maker, byHand: true)
    }

    func putBackT3() {
        model?.preferences.agents.t3TakenOut = false
        t3GaveUp = false
        connectT3(byHand: true)
    }

    /// What is switched on and not connected yet, tried again: an agent may have come to this Mac since. As the app starts, as any app opens, as
    /// the Mac wakes and as Settings shows it; a look at three folders when there is nothing to do.
    /// `anew`: a T3 that did not let the app in is asked once more. (Not as any app opens: each time its tool has to be started.)
    func connect(anew: Bool = true) {
        guard let settings = model?.preferences.agents else { return }
        if anew { t3GaveUp = false }
        for maker in AgentMaker.allCases where settings[maker] && !settings.hooked.contains(maker) { connect(maker) }
        if settings[.codex], settings.hooked.contains(.codex), !settings.codexHeard, hooks.file(.codex).isTrustedByCodex { model?.preferences.agents.codexHeard = true }
        connectT3()
    }

    /// The hooks as the switch has them. Put in where they never were; taken out by hand, they stay out; the app moved since, they lead to where
    /// it is now; still in with the switch off, out. No file of an agent's is touched when all is as it should be.
    private func connect(_ maker: AgentMaker, byHand: Bool = false) {
        guard let model, byHand || hooks.isTheApp() else { return }
        let file = hooks.file(maker), isOn = model.preferences.agents[maker]
        do throws(ClaudeSettingsFile.Failure) {
            switch try file.finding(isOn: isOn, helper: hooks.helper) {
            case .asItShouldBe:
                problems[maker] = nil
                note(maker, isIn: isOn)
            case .moved: put(true, maker)
            case .leftBehind: put(false, maker)
            case .takenOut:
                if !file.isFound {
                    problems[maker] = .notFound
                    note(maker, isIn: false)
                } else if model.preferences.agents.hooked.contains(maker) {
                    note(maker, isIn: false)
                    model.preferences.agents.takenOut.insert(maker)
                } else {
                    put(true, maker)
                }
            }
        } catch {
            // (Off, only where the hooks may still be in it.)
            problems[maker] = isOn || model.preferences.agents.hooked.contains(maker) ? error : nil
        }
    }

    private func note(_ maker: AgentMaker, isIn: Bool) {
        guard let model, model.preferences.agents.hooked.contains(maker) != isIn else { return }
        if isIn { model.preferences.agents.hooked.insert(maker) } else { model.preferences.agents.hooked.remove(maker) }
    }

    /// The hooks go into the agent's settings, or out of them.
    private func put(_ on: Bool, _ maker: AgentMaker) {
        let file = hooks.file(maker)
        do throws(ClaudeSettingsFile.Failure) {
            if on { try file.install(helper: hooks.helper) } else { try file.remove() }
            // Codex runs only what its user trusted as it stands: leading elsewhere, it has to be let in again. Settings says so until it is.
            // The same as before, they are trusted still.
            if maker == .codex { model?.preferences.agents.codexHeard = on && file.isTrustedByCodex }
            problems[maker] = nil
            note(maker, isIn: on)
            Log.agents.notice("agent hooks \(on ? "put in" : "taken out", privacy: .public)")
        } catch {
            problems[maker] = error
            Log.agents.error("agent hooks not \(on ? "put in" : "taken out", privacy: .public)")
        }
    }

    /// Seconds after which T3's server is looked for again: it is up a little later than its app.
    private static let t3Pauses: [Double] = [0, 3, 7, 20, 40]

    /// This Mac's T3 lets the app read its threads: by its own tool (`T3Local.invite`), once, without anybody having to do anything.
    private func connectT3(byHand: Bool = false) {
        guard t3Task == nil, !t3GaveUp, byHand || hooks.isTheApp(), canConnectT3 else { return }
        t3Task = Task { [weak self] in
            defer { self?.t3Task = nil }
            for pause in Self.t3Pauses {
                try? await Task.sleep(for: .seconds(pause))
                guard let self, !Task.isCancelled, self.canConnectT3 else { return }
                guard T3Local.origin() != nil else {
                    guard !NSRunningApplication.runningApplications(withBundleIdentifier: AgentHost.t3Bundle).isEmpty else { return }
                    continue
                }
                guard let link = await self.t3.connectThisMac() else { continue }
                guard let model = self.model else { return self.t3.forget(link) }
                model.preferences.agents.t3 = [link]
                return
            }
            self?.t3GaveUp = true
        }
    }

    private var canConnectT3: Bool {
        guard let settings = model?.preferences.agents else { return false }
        return settings.wantsT3 && settings.t3.isEmpty && T3Local.isInstalled
    }

    /// This Mac's T3 does not know the app any more. Taken back there by its user, it stays so; else it is connected anew.
    private func refused(_ link: T3Link) {
        guard link.isLocal else { return }
        Task { [weak self] in
            guard let wasTakenBack = await T3Connection.wasTakenBack(link), let self, let model = self.model, model.preferences.agents.t3.contains(link) else { return }
            Log.agents.notice("t3 here: \(wasTakenBack ? "taken back" : "to be connected anew", privacy: .public)")
            model.preferences.agents.t3.removeAll { $0 == link }
            self.t3.forget(link)
            guard wasTakenBack else { return self.connectT3() }
            model.preferences.agents.t3TakenOut = true
        }
    }

    // MARK: Lifecycle

    /// (Inside for the tests.)
    @ObservationIgnored weak var model: AppModel?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var launchToken: (any NSObjectProtocol)?
    @ObservationIgnored private var t3Task: Task<Void, Never>?
    @ObservationIgnored private var t3GaveUp = false

    func start(_ model: AppModel) {
        guard self.model == nil else { return }
        self.model = model
        hooks.isFree = { [weak self, weak model] in
            guard let self, let model else { return false }
            return model.banners.current == nil && !model.island.presentation.isOpen
                && !model.activity.isSuspended && (!model.isPictureScene || self.isDemo)
        }
        hooks.isFullscreen = { [weak model] in
            // (On one screen the app in front is the one that is seen. One just left counts as in full screen for 0.7 s more, and its icon came
            // back only then: measured, Dec 26.)
            guard NSScreen.screens.count > 1, let apps = model?.fullscreen.fullscreenApps, apps.contains($0.bundle) else { return false }
            return !apps.contains(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "")
        }
        hooks.isUp = { [weak model] in model?.banners.current == $0 }
        hooks.isCardOpen = { [weak model] in model?.island.presentation == .expanded(.agent) }
        hooks.isRowOpen = { [weak model] in
            if case .expanded(let page) = model?.island.presentation { page.hasLiveStrip } else { false }
        }
        hooks.post = { [weak model] kind, seconds in
            model?.banners.post(kind, duration: seconds, preempting: kind == .agentRequest)
            model?.haptics.play(.alert)
        }
        hooks.dismiss = { [weak model] in model?.banners.dismiss($0) }
        hooks.waitingBegins = { [weak model] in model?.controller.noticeCardBegins() }
        hooks.waitingEnded = { [weak model] in model?.controller.noticeCardEnded(.agent) }
        for maker in AgentMaker.allCases { connect(maker) }
        observe()
        connectT3()
        launchToken = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let isT3 = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier == AgentHost.t3Bundle
            MainActor.assumeIsolated { self?.connect(anew: isT3) }
        }
    }

    func stop() {
        guard model != nil else { return }
        generation += 1
        launchToken.map(NSWorkspace.shared.notificationCenter.removeObserver)
        launchToken = nil
        t3Task?.cancel()
        model = nil
        appWatch?.stop()
        appWatch = nil
        t3Others.stop()
        t3.stop()
        hush()
        hooks = Hooks()
    }

    /// No socket; everyone waiting asks in the terminal alone.
    private func hush() {
        socket?.stop()
        socket = nil
        isListening = false
        watches.values.forEach { $0.cancel() }
        watches = [:]
        clear()
        hosts = hosts.filter { host in asking.values.contains { WaitingQuestion.session($0.pid) == host.key } }
    }

    private func clear() {
        withdraw(requests.filter { asking[$0.id] == nil }.map(\.id))
        antigravity.values.forEach { $0.stop() }
        antigravity = [:]
        vibe.values.forEach { $0.stop() }
        vibe = [:]
        for session in chats.keys { unfollow(chat: session) }
        sessions = []
        (ends, waits, heard, goingOn) = ([:], [:], [:], [])
        (pending, notice, showing) = (nil, nil, nil)
    }

    private func observe() {
        guard let model else { return }
        let generation = generation
        // (And the apps in full screen, for `gather`.)
        let (settings, isTrusted, _) = withObservationTracking {
            (model.preferences.agents, model.permissions.accessibilityTrusted, model.fullscreen.fullscreenApps)
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.generation == generation else { return }
                self.observe()
            }
        }
        if settings != self.settings {
            self.settings = settings
            hushQuiet()
        }
        // (Handed back to where they run, unanswered; other apps' stay.)
        if !settings.asksHere, !isDemo { withdraw(requests.filter { asking[$0.id] == nil }.map(\.id)) }
        gather()
        watchApps(settings.apps && isTrusted)
        // (First, so that a machine linked just now is let go there before it is heard here.)
        t3Others.follow(!settings.t3Heard.isEmpty, known: Set(settings.t3.map(\.id)))
        t3.follow(settings.t3Heard)
        guard settings.hasHooks != (socket != nil) else { return }
        guard settings.hasHooks else {
            hush()
            return tellAgain()
        }
        let records = AgentRecords()
        let socket = AgentSocket { message, connection in
            // On the socket's queue: a file written is read there, not on the main thread.
            let maker = message.maker
            guard message.isAttended, var event = AgentEvent(message.payload, by: maker) else { connection?.answer(.leave); return }
            records.fill(&event)
            Task { @MainActor [weak self, event] in
                guard let self, self.socket != nil, self.settings[maker] else { connection?.answer(.leave); return }
                if maker == .codex, !self.settings.codexHeard { self.model?.preferences.agents.codexHeard = true }
                self.receive(event, process: message.parent, bundle: message.bundle, connection: connection)
            }
        } gone: { connection in
            Task { @MainActor [weak self] in self?.ended(connection) }
        }
        self.socket = socket
        isListening = socket.start()
        lookAround()
    }

    /// What is about of the agents just switched off by themselves goes; what they asked is asked where they run.
    /// (Inside for the tests.)
    func hushQuiet() {
        guard !isDemo else { return }
        withdraw(requests.filter { asking[$0.id] == nil && settings.isQuiet(brand(of: $0)) }.map(\.id))
        if let pending, settings.isQuiet(pending.session.brand) { self.pending = nil }
        for session in sessions where settings.isQuiet(session.brand) { end(session.id) }
    }

    // MARK: Claude's app

    /// What is at work in Claude's app already, which said so before there was anyone to hear it.
    private func lookAround() {
        guard settings[.claude], !settings.isQuiet(.claude), let host = hooks.app(ClaudeChats.bundle) else { return }
        Task { [weak self] in
            let chats = await Task.detached(priority: .utility) { ClaudeChats.atWork() }.value
            guard let self, self.socket != nil, !self.isDemo, !self.settings.isQuiet(.claude) else { return }
            for one in chats where self.ends[one.session] == nil && !self.sessions.contains(where: { $0.id == one.session }) {
                self.hosts[one.session] = host
                self.ends[one.session] = .some(nil)
                self.heard[one.session] = self.clock()
                self.sessions.append(AgentSession(id: one.session, project: one.project, title: one.chat.title, since: one.chat.began, host: host))
            }
        }
    }

    /// Seconds without a word of one at work after which its chat is looked at: its end may have been missed.
    static let quiet: TimeInterval = 90

    /// One said to be at work that Claude's app knows to be over goes. Looked at when the agents are (the open panel), never by the clock.
    private func checkQuiet() {
        guard !isDemo, socket != nil else { return }
        for session in working where session.host?.bundle == ClaudeChats.bundle && !goingOn.contains(session.id) && !requests.contains(where: { $0.session == session.id }) {
            guard clock().timeIntervalSince(heard[session.id] ?? .distantPast) > Self.quiet else { continue }
            let chat = hooks.chat
            heard[session.id] = clock()
            let since = clock()
            Task { [weak self] in
                guard let found = await chat(session.id), found.began == nil, let self, self.heard[session.id] == since else { return }
                self.end(session.id)
            }
        }
    }

    /// T3's threads again, which were cleared with the others.
    private func tellAgain() {
        for (link, sessions) in threads.values {
            toldThreads.subtract(sessions.compactMap(\.question?.id))
            take(link, sessions)
        }
    }

    private func watchApps(_ on: Bool) {
        guard on != (appWatch != nil) else { return }
        guard on else {
            appWatch?.stop()
            appWatch = nil
            return withdraw(Array(asking.keys))
        }
        let watch = WaitingApps()
        watch.asks = { [weak self] in self?.appAsks($0) }
        watch.gone = { [weak self] in self?.withdraw($0) }
        appWatch = watch
        watch.start()
    }

    // MARK: Demo

    /// Made-up agents in place of the real ones; nil: gone again.
    func demo(_ demo: AgentDemo?) {
        guard demo != nil || isDemo else { return }
        if hooks.isUp(.agentNotice) { hooks.dismiss(.agentNotice) }
        clear()
        withdraw(Array(asking.keys))
        isDemo = demo != nil
        guard let demo else {
            gather()
            lookAround()
            return tellAgain()
        }
        sessions = demo.sessions(now: clock())
        for request in demo.requests { add(request) }
        guard let session = sessions.first else { return }
        switch demo {
        case .done: announce(Notice(kind: .done, session: session, text: session.said ?? "", seconds: 254))
        case .failed: announce(Notice(kind: .failed, session: session, text: session.said ?? ""))
        case .needs: announce(Notice(kind: .needsUser, session: session, text: String(localized: "Claude Code is waiting for an answer")))
        default: break
        }
    }
}

/// Both, or nothing.
nonisolated private func zip<A, B>(_ a: A?, _ b: B?) -> (A, B)? { if let a, let b { (a, b) } else { nil } }

nonisolated extension AgentSession.State {
    init(_ state: T3Session.State) {
        self = switch state {
        case .working: .working
        case .asks: .asks
        case .done: .done
        case .failed: .failed
        }
    }
}

nonisolated extension AgentRequest {
    /// What a thread of T3's waits for: told of here, answered in T3.
    init(_ thread: T3Session, _ question: T3Session.Question, session: String, machine: String?) {
        let mind = AgentMind.names(thread), t3 = AgentBrand.t3.name
        let place = [machine ?? "", thread.project].filter { !$0.isEmpty }.joined(separator: " · ")
        var parts: [Part] = []
        if let said = thread.said { parts.append(Part(look: .plain, text: said)) }
        self.init(id: UUID(), session: session, agent: nil, agentName: nil, kind: .elsewhere, asker: mind.map { String(localized: "\($0) in \(t3)") } ?? t3, project: place.nonEmpty ?? t3,
                  title: question.isOpen ? (question.id.hasPrefix("plan ") ? String(localized: "Its plan is ready") : String(localized: "Has a question")) : String(localized: "Asks for a permission"),
                  parts: parts.isEmpty ? [Part(look: .plain, text: thread.title)] : parts, signature: question.id)
    }
}
