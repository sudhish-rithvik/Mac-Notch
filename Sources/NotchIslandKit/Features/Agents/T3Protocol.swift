import CryptoKit
import Foundation

/// A T3 Code server the app listens to: this Mac's own, or another machine's. What proves it (`T3Secret`) is in the Keychain.
nonisolated struct T3Link: Codable, Sendable, Equatable, Identifiable {
    /// The server's own ID ("environment").
    var id: String
    /// The machine's name.
    var name: String
    var origin: URL
    /// This Mac's: its port may be another one tomorrow, so it is looked up (`T3Local`).
    var isLocal = false
}

/// A one-time link T3 makes under Settings ▸ Sharing & access, or `t3 pair` prints.
nonisolated struct T3Invite: Equatable, Sendable {
    var origin: URL
    var token: String

    enum Problem: Error, Equatable {
        case notALink
        /// Neither https nor a machine at home: what it says could be read on the way.
        case notSafe
    }

    init(origin: URL, token: String) { (self.origin, self.token) = (origin, token) }

    /// From what was pasted: `https://host/pair#token=…`, T3's hosted `…/pair?host=<address>#token=…`, `t3code://pair?pairingUrl=…`,
    /// or lines with one of them in.
    init(_ text: String) throws(Problem) {
        for word in text.split(whereSeparator: \.isWhitespace) where word.contains("://") {
            guard let parts = URLComponents(string: String(word)), let scheme = parts.scheme?.lowercased() else { continue }
            let query = parts.queryItems ?? []
            if scheme.hasPrefix("t3") {
                guard let inner = query.first(where: { $0.name == "pairingUrl" })?.value, inner.lowercased().hasPrefix("http") else { continue }
                self = try T3Invite(inner)
                return
            }
            var fragment = URLComponents()
            fragment.percentEncodedQuery = parts.percentEncodedFragment
            guard ["http", "https"].contains(scheme), let token = (fragment.queryItems ?? query).first(where: { $0.name == "token" })?.value, !token.isEmpty else { continue }
            let address = query.first { $0.name == "host" }?.value.map { $0.contains("://") ? $0 : "https://" + $0 } ?? String(word)
            guard let origin = Self.origin(address) else { continue }
            guard Self.isSafe(origin) else { throw .notSafe }
            self.init(origin: origin, token: token)
            return
        }
        throw .notALink
    }

    static func origin(_ address: String) -> URL? {
        guard let parts = URLComponents(string: address), let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme), let host = parts.host, !host.isEmpty
        else { return nil }
        var origin = URLComponents()
        (origin.scheme, origin.host, origin.port) = (scheme, host, parts.port)
        return origin.url
    }

    /// https, or a machine of the user's own network (Tailscale's too, by its number).
    static func isSafe(_ origin: URL) -> Bool {
        if origin.scheme == "https" { return true }
        guard let host = origin.host()?.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]")) else { return false }
        if host == "localhost" || host.hasSuffix(".local") || host == "::1" { return true }
        if host.contains(":") { return host.hasPrefix("fe80:") || host.hasPrefix("fd") || host.hasPrefix("fc") }
        let numbers = host.split(separator: ".").compactMap { UInt8($0) }
        guard numbers.count == 4, host.split(separator: ".").count == 4 else { return !host.contains(".") }
        return switch (numbers[0], numbers[1]) {
        case (127, _), (10, _), (192, 168), (169, 254), (172, 16...31), (100, 64...127): true
        default: false
        }
    }
}

/// What a paired server knows the app by: a token that only works with this key, which never leaves the Mac.
nonisolated struct T3Secret: Codable, Sendable, Equatable {
    var token = ""
    var expires = Date.distantPast
    var key = P256.Signing.PrivateKey().rawRepresentation

    /// "DPoP" (RFC 9449): the request's method and address, signed, good for one use.
    func proof(_ method: String, _ url: URL, now: Date = Date()) throws -> String {
        let key = try P256.Signing.PrivateKey(rawRepresentation: key), point = key.publicKey.rawRepresentation
        var address = URLComponents(url: url, resolvingAgainstBaseURL: false)
        address?.query = nil
        address?.fragment = nil
        var claims: [String: Any] = ["htm": method, "htu": address?.string ?? url.absoluteString, "jti": UUID().uuidString, "iat": Int(now.timeIntervalSince1970)]
        if !token.isEmpty { claims["ath"] = Self.base64(Data(SHA256.hash(data: Data(token.utf8)))) }
        let header: [String: Any] = ["typ": "dpop+jwt", "alg": "ES256", "jwk": ["kty": "EC", "crv": "P-256", "x": Self.base64(point.prefix(32)), "y": Self.base64(point.suffix(32))]]
        let options: JSONSerialization.WritingOptions = [.sortedKeys, .withoutEscapingSlashes]
        let text = try Self.base64(JSONSerialization.data(withJSONObject: header, options: options)) + "." + Self.base64(JSONSerialization.data(withJSONObject: claims, options: options))
        return try text + "." + Self.base64(key.signature(for: Data(text.utf8)).rawRepresentation)
    }

    static func base64(_ data: some DataProtocol) -> String {
        Data(data).base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
    }
}

/// A thread of T3's as the notch shows it.
nonisolated struct T3Session: Sendable, Equatable {
    enum State: Sendable, Equatable { case working, asks, done, failed }
    struct Question: Sendable, Equatable {
        var id: String
        /// An answer to pick or write; else a yes to something it wants to do.
        var isOpen: Bool
    }
    /// An agent the thread's own one sent out. Nothing in it: T3 says only that there is one.
    struct Helper: Sendable, Equatable {
        var provider = "", model = ""
        /// What it was sent out for.
        var errand: String?
    }

    var thread: String
    var title: String
    var project: String
    var said: String?
    /// "claudeAgent", "codex_2".
    var provider: String
    /// "claude-opus-5-6", "gemini-4-neon".
    var model = ""
    var state: State
    var since: Date?
    var ended: Date?
    /// It was open in T3 as it ended: T3 takes it as looked at from then on, whether anyone was there or not.
    var wasOpen = false
    /// Its turn is over, and it waits for what it left running: an agent it sent out, a command. Nothing is heard of it meanwhile.
    var isInBackground = false
    /// Those it sent out that are at work now; while it asks, the one of them that does.
    var helpers: [Helper] = []
    /// The thread's own agent does nothing meanwhile: it waits for them.
    var isLeftToThem = false
    var question: Question?
}

/// T3's own list of threads ("shell"), kept as its server tells of it.
nonisolated struct T3Shell: Sendable {
    private struct Thread: Sendable, Equatable {
        var id, project, title, provider, model, status: String
        var isRunning, isInBackground, isSettled, isQuiet, hasPlan: Bool
        /// The thread the user talks in, of an agent sent out from it, and the one that sent it out.
        var root, parent: String?
        /// Its turn goes on, and stands still until an agent it sent out is done.
        var isBlocked = false
        /// What its ended turn left running: the agents (their threads, where T3 says which) and whether there is anything besides.
        var sent: [Sent] = []
        var hasOwnTask = false
        /// How many agents of its own T3 counts at work.
        var agents = 0
        var question: T3Session.Question?
        var said, error: String?
        var began, completed, visited, snoozed: Date?

        var isAtWork: Bool { isRunning || isInBackground }
    }
    private struct Sent: Sendable, Equatable { var thread, errand: String? }

    private var threads: [String: Thread] = [:]
    private var projects: [String: String] = [:]
    /// The whole list has come.
    private(set) var isWhole = false

    /// How long a thread's end is told of when nobody comes to look.
    static let longest: TimeInterval = 24 * 3600
    /// Seconds after a thread's end in which T3 itself marks the one that is open as looked at.
    static let atOnce: TimeInterval = 2

    /// False: the server has lost count, and the list is to be asked for anew.
    mutating func take(_ value: [String: Any]) -> Bool {
        switch value["kind"] as? String {
        case "snapshot":
            guard let list = value["snapshot"] as? [String: Any] else { return true }
            // A second one only adds to the projects (their repositories, found meanwhile): its list of threads is empty, and says nothing.
            let isMore = isWhole && value["resolvedRepositoryIdentityRoots"] != nil
            if !isMore { (threads, projects) = ([:], [:]) }
            for project in list["projects"] as? [[String: Any]] ?? [] { add(project: project) }
            for thread in list["threads"] as? [[String: Any]] ?? [] { add(thread) }
            isWhole = true
        case "thread.updated":
            guard let thread = value["thread"] as? [String: Any] else { return true }
            if value["location"] as? String == "archive" { threads[thread["id"] as? String ?? ""] = nil } else { add(thread) }
        case "thread.removed": threads[value["threadId"] as? String ?? ""] = nil
        case "project.updated": if let project = value["project"] as? [String: Any] { add(project: project) }
        case "project.removed": projects[value["projectId"] as? String ?? ""] = nil
        case "snapshot-required": return false
        default: break
        }
        return true
    }

    private mutating func add(project: [String: Any]) {
        guard let id = project["id"] as? String else { return }
        let folder = AgentText.project(project["workspaceRoot"] as? String ?? "")
        projects[id] = AgentText.visible((project["title"] as? String).flatMap(\.nonEmpty) ?? folder)
    }

    private mutating func add(_ value: [String: Any]) {
        guard let id = value["id"] as? String else { return }
        func text(_ key: String) -> String? { value[key] as? String }
        func date(_ key: String) -> Date? { text(key).flatMap(Self.date) }
        guard text("archivedAt") == nil, text("deletedAt") == nil else { threads[id] = nil; return }
        let lineage = value["lineage"] as? [String: Any], message = value["latestVisibleMessage"] as? [String: Any], request = value["pendingRuntimeRequest"] as? [String: Any]
        let status = text("status") ?? "idle", isSettled = text("settledOverride") == "settled"
        let isRunning = text("activityRunStatus") != nil || ["queued", "preparing", "starting", "running", "waiting"].contains(status)
        let tasks = Self.tasks(value["pendingBackgroundTasks"], isWoken: value["latestRunBackgroundWake"] as? Bool ?? false, isSettled: isSettled)
        threads[id] = Thread(
            id: id, project: text("projectId") ?? "", title: AgentRecords.name(text("title") ?? ""), provider: text("providerInstanceId") ?? "",
            model: (value["modelSelection"] as? [String: Any])?["model"] as? String ?? "", status: status,
            isRunning: isRunning, isInBackground: !isRunning && status == "completed" && tasks.isAtWork, isSettled: isSettled, isQuiet: value["latestRunQuiet"] as? Bool ?? false, hasPlan: value["hasActionableProposedPlan"] as? Bool ?? false,
            root: lineage?["relationshipToParent"] as? String == "subagent" ? lineage?["rootThreadId"] as? String : nil, parent: lineage?["parentThreadId"] as? String,
            isBlocked: value["blockedOnThreadWait"] as? Bool ?? false, sent: tasks.sent, hasOwnTask: tasks.hasOwn, agents: value["runningSubagentCount"] as? Int ?? 0,
            // (Signing in again is T3's own business.)
            question: (request?["kind"] as? String == "auth_refresh" ? nil : request?["id"] as? String).map { T3Session.Question(id: $0, isOpen: (request?["kind"] as? String ?? "").hasPrefix("user")) }
                ?? tasks.question,
            said: message?["role"] as? String == "assistant" ? AgentText.gist(message?["text"] as? String ?? "").nonEmpty : nil,
            error: text("lastError").map { AgentText.gist($0) },
            began: date("activityRunStartedAt") ?? date("latestRunStartedAt"), completed: date("latestRunCompletedAt"), visited: date("lastVisitedAt"), snoozed: date("snoozedUntil"))
    }

    /// What it left running as its turn ended, by T3's own rule: it is at work as long as an agent it sent out is, or a command it waits for. One it only
    /// started (a server, a watch over a pull request) keeps nothing at work, unless that is what woke it last.
    private static func tasks(_ value: Any?, isWoken: Bool, isSettled: Bool) -> (isAtWork: Bool, hasOwn: Bool, sent: [Sent], question: T3Session.Question?) {
        var hasOwn = false, sent: [Sent] = [], question: T3Session.Question?
        for task in value as? [[String: Any]] ?? [] {
            let id = task["taskId"] as? String ?? "", kind = task["kind"] as? String ?? ""
            if kind == "subagent" {
                sent.append(Sent(thread: task["childThreadId"] as? String, errand: (task["description"] as? String).map { AgentText.gist($0) }?.nonEmpty))
            } else if task["awaited"] as? Bool == true || !["command", "monitor"].contains(kind) { hasOwn = true }
            if kind == "monitor", isWoken, !isSettled, !id.hasPrefix("pull-request-watch:") { hasOwn = true }
            if task["needsUserAction"] as? Bool == true { question = .init(id: "task " + id + " " + (task["needsUserActionAt"] as? String ?? ""), isOpen: true) }
        }
        return (hasOwn || !sent.isEmpty, hasOwn, sent, question)
    }

    /// Who is at work in a thread: its own agent, and those it sent out (`below`, all the way down). One that only waits for another it sent out
    /// itself is not.
    private static func workers(_ thread: Thread, _ below: [Thread]) -> (own: Bool, helpers: [T3Session.Helper], since: Date?) {
        let left = Dictionary((below + [thread]).filter { !$0.isRunning }.flatMap(\.sent).compactMap { sent in sent.thread.map { ($0, sent.errand) } }, uniquingKeysWith: { a, _ in a })
        let known = Set(below.map(\.id)), busy = below.filter { $0.isAtWork || left.keys.contains($0.id) }
        let atWork = busy.filter { one in
            let waits = busy.contains { $0.parent == one.id }
            return one.isRunning ? !(one.isBlocked && waits) : one.hasOwnTask || !waits
        }.sorted { ($0.began ?? .distantPast, $0.id) < ($1.began ?? .distantPast, $1.id) }
        // (Some have no thread to be found by.)
        let unknown = max(thread.agents - busy.count { $0.parent == thread.id }, thread.isRunning ? 0 : thread.sent.count { $0.thread.map { !known.contains($0) } ?? true }, 0)
        let helpers = atWork.map { T3Session.Helper(provider: $0.provider, model: $0.model, errand: $0.title.nonEmpty ?? left[$0.id] ?? nil) }
            + (0..<unknown).map { T3Session.Helper(errand: thread.sent.filter { $0.thread.map { !known.contains($0) } ?? true }.dropFirst($0).first?.errand) }
        let own = helpers.isEmpty || (thread.isRunning ? !thread.isBlocked : thread.isInBackground && thread.hasOwnTask)
        return (own, helpers, atWork.compactMap(\.began).first)
    }

    static func date(_ text: String) -> Date? {
        (try? Date(text, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true))) ?? (try? Date(text, strategy: .iso8601))
    }

    /// What is going on, the first begun first: what works, what asks, and what has ended and nobody has looked at in T3 since
    /// (T3's own green dot goes by the same). The one that was open in T3 as it ended is told of too (`wasOpen`).
    func sessions(now: Date = Date()) -> [T3Session] {
        let sent = Dictionary(grouping: threads.values.filter { $0.root != nil }, by: { $0.root! })
        let roots = threads.values.filter { $0.root == nil }.sorted { ($0.began ?? .distantPast, $0.id) < ($1.began ?? .distantPast, $1.id) }
        return roots.compactMap { thread -> T3Session? in
            let below = (sent[thread.id] ?? []).sorted { $0.id < $1.id }, asking = thread.question == nil ? below.first { $0.question != nil } : nil
            let question = thread.question ?? asking?.question
            let isUnseen = thread.completed.map { end in
                !["interrupted", "cancelled"].contains(thread.status) && !thread.isQuiet && !thread.isSettled && thread.snoozed.map { $0 <= now } ?? true
                    && thread.visited.map { $0.timeIntervalSince(end) < Self.atOnce } ?? false && now.timeIntervalSince(end) < Self.longest
            } ?? false
            let isRunning = thread.isRunning || below.contains(where: \.isRunning), isInBackground = !isRunning && (thread.isInBackground || below.contains(where: \.isInBackground))
            let state: T3Session.State, isOver = question == nil && !isRunning && !isInBackground
            if question != nil { state = .asks } else if isRunning || isInBackground { state = .working } else if !isUnseen { return nil } else {
                state = thread.status == "failed" ? .failed : thread.hasPlan ? .asks : .done
            }
            var (own, helpers, since) = state == .working ? Self.workers(thread, below) : (true, [], nil)
            if let asking { (own, helpers) = (false, [.init(provider: asking.provider, model: asking.model, errand: asking.title.nonEmpty)]) }
            // The one that is at work, or asks, is heard.
            let one = own ? thread : asking ?? below.first { $0.said != nil && $0.isAtWork }
            return T3Session(thread: thread.id, title: thread.title, project: projects[thread.project] ?? "", said: state == .failed ? thread.error ?? thread.said : one?.said,
                             provider: thread.provider, model: thread.model, state: state, since: own ? thread.began : since ?? thread.began, ended: state == .done || state == .failed ? thread.completed : nil,
                             wasOpen: isOver && thread.completed.flatMap { end in thread.visited.map { $0 >= end } } ?? false, isInBackground: isInBackground && state == .working, helpers: helpers, isLeftToThem: !own,
                             question: question ?? (state == .asks ? .init(id: "plan " + thread.id, isOpen: true) : nil))
        }
    }
}

/// This Mac's own T3.
nonisolated enum T3Local {
    /// `NI_T3_DIR`: another folder than `~/.t3`, for trying things out.
    static var folder: URL { other ?? URL.homeDirectory.appending(path: ".t3", directoryHint: .isDirectory) }
    private static var other: URL? {
        ProcessInfo.processInfo.environment["NI_T3_DIR"].flatMap { $0.isEmpty ? nil : URL(filePath: $0, directoryHint: .isDirectory) }
    }
    private static var tool: URL { URL.homeDirectory.appending(path: ".t3/bin/t3") }

    static var isInstalled: Bool { FileManager.default.isExecutableFile(atPath: tool.path) }

    /// Where its server listens now; nil: it does not run.
    static func origin() -> URL? {
        guard let data = try? Data(contentsOf: folder.appending(path: "userdata/server-runtime.json")), let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let pid = root["pid"] as? Int32, kill(pid, 0) == 0, let origin = (root["origin"] as? String).flatMap(T3Invite.origin), T3Invite.isSafe(origin) else { return nil }
        return origin
    }

    /// Has T3 itself make a one-time link that only lets its threads be read (`t3 pair`), as its user could in a terminal.
    @concurrent static func invite() async -> T3Invite? {
        guard let origin = origin() else { return nil }
        let process = Process(), output = Pipe()
        process.executableURL = tool
        process.arguments = ["pair", "--scope", T3Connection.scope, "--label", "Mac-Notch"] + (other.map { ["--base-dir", $0.path] } ?? [])
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        DispatchQueue.global().asyncAfter(deadline: .now() + 20) { if process.isRunning { process.terminate() } }
        let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        guard let token = (try? T3Invite(text))?.token else { return nil }
        return T3Invite(origin: origin, token: token)
    }
}
