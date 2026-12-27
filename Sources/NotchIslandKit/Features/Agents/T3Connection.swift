import Foundation

/// Listens to one T3 server for as long as it runs: its list of threads over a WebSocket, only read. T3 speaks when something
/// changes; between that it costs nothing, but for a sign of life to another machine's server, without which a tunnel is closed.
nonisolated final class T3Connection: Sendable {
    /// All it may do there.
    static let scope = "orchestration:read"
    static let version = "2"

    enum State: Sendable, Equatable {
        case connecting, on
        /// Not running, asleep, or no way to it.
        case offline
        /// It does not know the app any more: the link was taken back there, or has run out.
        case refused
        /// It speaks another version of T3's language.
        case unknownVersion
    }

    enum Failure: Error, Equatable { case unreachable, refused, unknownVersion }

    enum News: Sendable {
        case state(State)
        case sessions([T3Session])
        case renewed(T3Secret)
    }

    let link: T3Link
    private let secret: T3Secret
    private let tell: @Sendable (News) async -> Void

    init(link: T3Link, secret: T3Secret, tell: @escaping @Sendable (News) async -> Void) { (self.link, self.secret, self.tell) = (link, secret, tell) }

    /// Seconds before it tries again, longer each time.
    private static let pauses: [Double] = [3, 10, 30, 60, 120]
    /// What an agent writes as it works is passed on no more often than this.
    private static let calm: TimeInterval = 2
    private static let signOfLife: Duration = .seconds(50)
    /// A token lasts an hour, and can be asked anew with its key for thirty days after the last time. So each new connection asks
    /// for one, and a connection that holds for days is made anew once a day.
    private static let renewal: TimeInterval = 5 * 60
    private static let longest: Duration = .seconds(24 * 3600)

    /// Follows no other address than the one it was given: the token is not carried on to one a server names.
    private final class Straight: NSObject, URLSessionTaskDelegate, Sendable {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping @Sendable (URLRequest?) -> Void) { completionHandler(nil) }
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        (configuration.httpShouldSetCookies, configuration.urlCache, configuration.timeoutIntervalForRequest) = (false, nil, 20)
        return URLSession(configuration: configuration, delegate: Straight(), delegateQueue: nil)
    }()

    // MARK: Listening

    @concurrent func run() async {
        var secret = secret, tries = 0
        while !Task.isCancelled {
            do {
                guard let origin = link.isLocal ? T3Local.origin() : link.origin else { throw Failure.unreachable }
                if secret.expires.timeIntervalSinceNow < Self.renewal {
                    secret = try await Self.renewed(secret, at: origin)
                    await tell(.renewed(secret))
                }
                try await listen(origin, secret) { tries = 0 }
            } catch {
                guard !Task.isCancelled else { return }
                let failure = error as? Failure ?? .unreachable
                Log.agents.info("t3 connection ended: \(String(describing: failure), privacy: .public)")
                if failure == .refused { return await tell(.state(.refused)) }
                // A blink of the network is not told of.
                if tries > 0 || failure == .unknownVersion { await tell(.state(failure == .unknownVersion ? .unknownVersion : .offline)) }
                let pause = failure == .unknownVersion ? 3600 : Self.pauses[min(tries, Self.pauses.count - 1)]
                tries += 1
                try? await Task.sleep(for: .seconds(pause), tolerance: .seconds(pause / 3))
            }
        }
    }

    private func listen(_ origin: URL, _ secret: T3Secret, whole: () -> Void) async throws {
        let ticket = try await Self.ask(origin, "api/auth/websocket-ticket", secret: secret)["ticket"] as? String ?? ""
        guard !ticket.isEmpty, var address = URLComponents(url: origin.appending(path: "ws"), resolvingAgainstBaseURL: false) else { throw Failure.unreachable }
        address.scheme = origin.scheme == "https" ? "wss" : "ws"
        address.queryItems = [URLQueryItem(name: "orchestrationProtocol", value: Self.version), URLQueryItem(name: "wsTicket", value: ticket)]
        let socket = Self.session.webSocketTask(with: address.url!)
        socket.maximumMessageSize = 64 << 20
        socket.resume()
        defer { socket.cancel(with: .goingAway, reason: nil) }
        try await withTaskCancellationHandler {
            try await withThrowingTaskGroup { group in
                if !link.isLocal { group.addTask { try await Self.keepAlive(socket) } }
                group.addTask {
                    try await Task.sleep(for: Self.longest, tolerance: .seconds(1800))
                    socket.cancel(with: .goingAway, reason: nil)
                }
                try await hear(socket, whole: whole)
                group.cancelAll()
            }
        } onCancel: { socket.cancel(with: .goingAway, reason: nil) }
    }

    private static func keepAlive(_ socket: URLSessionWebSocketTask) async throws {
        while true {
            try await Task.sleep(for: signOfLife, tolerance: .seconds(10))
            let answer = Answered()
            socket.sendPing { if $0 == nil { answer.set() } }
            try await Task.sleep(for: .seconds(10), tolerance: .seconds(3))
            // The machine has gone to sleep, or the way to it is another one now.
            if !answer.isSet { return socket.cancel(with: .abnormalClosure, reason: nil) }
        }
    }

    private final class Answered: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false
        var isSet: Bool { lock.withLock { value } }
        func set() { lock.withLock { value = true } }
    }

    private func hear(_ socket: URLSessionWebSocketTask, whole: () -> Void) async throws {
        var shell = T3Shell(), told: [T3Session]?, toldAt = Date.distantPast
        try await Self.send(["_tag": "Request", "id": "1", "tag": "orchestration.subscribeShell", "payload": ["omitOlderSettled": true, "omitIdleSubagents": true], "headers": [] as [String]], to: socket)
        while true {
            let data: Data = switch try await socket.receive() {
            case .data(let data): data
            case .string(let text): Data(text.utf8)
            @unknown default: Data()
            }
            let messages = try JSONSerialization.jsonObject(with: data)
            for message in messages as? [[String: Any]] ?? [messages as? [String: Any] ?? [:]] {
                switch message["_tag"] as? String {
                case "Chunk":
                    for value in message["values"] as? [[String: Any]] ?? [] where !shell.take(value) { throw Failure.unreachable }
                    try await Self.send(["_tag": "Ack", "requestId": "1"], to: socket)
                case "Ping": try await Self.send(["_tag": "Pong"], to: socket)
                case "Exit", "Defect", "ClientProtocolError": throw Failure.unreachable
                default: break
                }
            }
            guard shell.isWhole else { continue }
            let now = shell.sessions()
            if told == nil {
                whole()
                await tell(.state(.on))
            } else if now == told! || (Self.differOnlyInWords(now, told!) && Date().timeIntervalSince(toldAt) < Self.calm) {
                continue
            }
            (told, toldAt) = (now, Date())
            await tell(.sessions(now))
        }
    }

    static func differOnlyInWords(_ a: [T3Session], _ b: [T3Session]) -> Bool {
        func silent(_ sessions: [T3Session]) -> [T3Session] { sessions.map { var session = $0; session.said = nil; return session } }
        return silent(a) == silent(b)
    }

    private static func send(_ message: [String: Any], to socket: URLSessionWebSocketTask) async throws {
        try await socket.send(.string(String(decoding: JSONSerialization.data(withJSONObject: message), as: UTF8.self)))
    }

    // MARK: Letting it in

    /// The one-time link for a token that lasts, and who is at the other end.
    @concurrent static func pair(_ invite: T3Invite, isLocal: Bool) async throws -> (T3Link, T3Secret) {
        let (id, about) = try await about(invite.origin)
        if let version = about["orchestrationProtocolVersion"] as? Int, String(version) != Self.version { throw Failure.unknownVersion }
        let fresh = T3Secret()
        let secret = try await token(fresh, at: invite.origin, [
            "subject_token": invite.token, "subject_token_type": "urn:t3:params:oauth:token-type:environment-bootstrap", "scope": scope,
            "client_label": "Mac-Notch", "client_device_type": "desktop", "client_os": "macOS",
        ])
        let name = AgentText.visible((about["label"] as? String)?.nonEmpty ?? invite.origin.host() ?? "T3")
        return (T3Link(id: id, name: name, origin: invite.origin, isLocal: isLocal), secret)
    }

    /// Who is there: said to anyone who asks.
    private static func about(_ origin: URL) async throws -> (id: String, all: [String: Any]) {
        let about = try await ask(origin, ".well-known/t3/environment", method: "GET", secret: nil)
        guard let id = about["environmentId"] as? String, !id.isEmpty else { throw Failure.unreachable }
        return (id, about)
    }

    /// Why this Mac's T3 does not know the app any more. True: its user took the link back there (Sharing & access). False: T3 was set up anew, the
    /// key is no longer in the Keychain, or nobody used it for a month. nil: there is nobody to ask.
    @concurrent static func wasTakenBack(_ link: T3Link) async -> Bool? {
        guard let origin = T3Local.origin(), let id = try? await about(origin).id else { return nil }
        guard id == link.id, let secret = T3Keychain.read(link.id) else { return false }
        return secret.expires.timeIntervalSinceNow > -25 * 86_400
    }

    static func renewed(_ secret: T3Secret, at origin: URL) async throws -> T3Secret {
        try await token(T3Secret(key: secret.key), at: origin, ["subject_token": secret.token, "subject_token_type": "urn:ietf:params:oauth:token-type:access_token"])
    }

    private static func token(_ secret: T3Secret, at origin: URL, _ fields: [String: String]) async throws -> T3Secret {
        var form = fields
        form["grant_type"] = "urn:ietf:params:oauth:grant-type:token-exchange"
        form["requested_token_type"] = "urn:ietf:params:oauth:token-type:access_token"
        let answer = try await ask(origin, "oauth/token", secret: secret, form: form)
        guard let token = answer["access_token"] as? String, !token.isEmpty else { throw Failure.refused }
        return T3Secret(token: token, expires: Date().addingTimeInterval(answer["expires_in"] as? Double ?? 0), key: secret.key)
    }

    /// `secret`: signed with its key, and with its token once there is one.
    private static func ask(_ origin: URL, _ path: String, method: String = "POST", secret: T3Secret?, form: [String: String]? = nil) async throws -> [String: Any] {
        let url = origin.appending(path: path)
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(version, forHTTPHeaderField: "x-t3-orchestration-protocol")
        if let secret {
            request.setValue(try secret.proof(method, url), forHTTPHeaderField: "dpop")
            if !secret.token.isEmpty { request.setValue("DPoP " + secret.token, forHTTPHeaderField: "authorization") }
        }
        if let form {
            let plain = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "content-type")
            request.httpBody = Data(form.map { $0 + "=" + ($1.addingPercentEncoding(withAllowedCharacters: plain) ?? "") }.joined(separator: "&").utf8)
        }
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        // (A tunnel whose machine is away answers for it, with 5xx or a page of its own.)
        if status == 401 || status == 403 { throw Failure.refused }
        if status == 400 { throw Failure.unknownVersion }
        guard status == 200, let answer = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { throw Failure.unreachable }
        return answer
    }
}

/// The servers' tokens and keys, in the Keychain of this Mac: not in the settings file, nor in iCloud.
nonisolated enum T3Keychain {
    private static func query(_ id: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "com.davidvarga.notchisland.t3", kSecAttrAccount: id]
    }

    static func read(_ id: String) -> T3Secret? {
        var query = query(id), result: CFTypeRef?
        query[kSecReturnData] = true
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(T3Secret.self, from: data)
    }

    @discardableResult static func write(_ secret: T3Secret, _ id: String) -> Bool {
        guard let data = try? JSONEncoder().encode(secret) else { return false }
        let status = SecItemUpdate(query(id) as CFDictionary, [kSecValueData: data] as CFDictionary)
        guard status == errSecItemNotFound else { return status == errSecSuccess }
        let new = query(id).merging([kSecValueData: data, kSecAttrLabel: "Mac-Notch – T3 Code", kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 }
        return SecItemAdd(new as CFDictionary, nil) == errSecSuccess
    }

    static func remove(_ id: String) { SecItemDelete(query(id) as CFDictionary) }
}
