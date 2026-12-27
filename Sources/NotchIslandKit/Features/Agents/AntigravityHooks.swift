import Foundation
import SQLite3

/// Antigravity's hooks (its app and `agy` in a terminal read the same `~/.gemini/config/hooks.json`): a member of its own in the
/// file for whoever puts some in. Antigravity waits for every hook and reads JSON from it. Its hook before a tool is left alone on
/// purpose: an answer from it would allow the tool.
nonisolated enum AntigravityHooks {
    static let key = "\"notchisland\""
    static let events = ["PreInvocation", "PostToolUse", "Stop"]
    /// Seconds a hook may take before Antigravity goes on without it.
    static let timeout = 10

    static func command(helper: String) -> String {
        let path = ClaudeHooks.quoted(helper)
        return "[ -x \(path) ] && exec \(path) tell --antigravity; echo '{}'"
    }

    static func adding(helper: String, to text: String) throws(ClaudeHooks.Problem) -> String {
        let handler = "{\"type\": \"command\", \"command\": \(written(command(helper: helper))), \"timeout\": \(timeout)}"
        let ours = """
        {
            "PreInvocation": [\(handler)],
            "PostToolUse": [{"matcher": "*", "hooks": [\(handler)]}],
            "Stop": [\(handler)]
          }
        """
        return try changed(text, ours: ours)
    }

    static func removing(from text: String) throws(ClaudeHooks.Problem) -> String {
        guard try members(text).contains(where: { $0.key == key }) else { return text }
        return try changed(text, ours: nil)
    }

    static func commands(in text: String) throws(ClaudeHooks.Problem) -> [String] {
        guard case .raw(let ours)? = try members(text).first(where: { $0.key == key })?.value,
              let root = (try? JSONSerialization.jsonObject(with: Data(ours.utf8))) as? [String: Any] else { return [] }
        return root.values.flatMap { ($0 as? [[String: Any]] ?? []).flatMap { [$0] + ($0["hooks"] as? [[String: Any]] ?? []) } }
            .compactMap { $0["command"] as? String }.filter(ClaudeHooks.isOurs)
    }

    private static func members(_ text: String) throws(ClaudeHooks.Problem) -> [JSONPiece.Member] {
        guard (try? JSONSerialization.jsonObject(with: Data(text.utf8))) is [String: Any], let members = JSONSplitter.members(text) else { throw .unreadable }
        return members
    }

    private static func changed(_ text: String, ours: String?) throws(ClaudeHooks.Problem) -> String {
        var lines = try members(text).filter { $0.key != key }.compactMap { member in
            if case .raw(let value) = member.value { "  \(member.key): \(value)" } else { nil }
        }
        if let ours { lines.append("  \(key): \(ours)") }
        let new = lines.isEmpty ? "{}\n" : "{\n" + lines.joined(separator: ",\n") + "\n}\n"
        guard (try? JSONSerialization.jsonObject(with: Data(new.utf8))) is [String: Any] else { throw .unreadable }
        return new
    }

    private static func written(_ text: String) -> String {
        if case .raw(let raw) = JSONPiece.string(text) { raw } else { "\"\"" }
    }
}

nonisolated extension AgentEvent {
    /// What Antigravity tells of itself, in its own words.
    init?(antigravity root: [String: Any]) {
        guard let name = root["hookEventName"] as? String, let conversation = root["conversationId"] as? String, !conversation.isEmpty else { return nil }
        // An agent it sent out has a conversation of its own, under the one the user talks in.
        let main = (root["rootConversationId"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? conversation
        let folder = (root["workspacePaths"] as? [String])?.first ?? root["cwd"] as? String ?? ""
        self.init(session: main, agent: main == conversation ? nil : conversation,
                  project: Self.project(folder, else: AgentMaker.antigravity.name), kind: .used(signature: name), maker: .antigravity)
        transcript = root["transcriptPath"] as? String
        asked = (root["lastUserInput"] as? String).map { AgentText.gist($0, most: 80) }
        guard agent == nil else { return }
        switch name {
        case "PreInvocation": if root["invocationNum"] as? Int ?? 0 == 0 { kind = .began }
        case "PostToolUse": break
        case "Stop":
            switch root["terminationReason"] as? String ?? "" {
            case "ERROR": kind = .failed(AgentText.gist(root["error"] as? String ?? "").nonEmpty ?? Self.failure(""))
            case "USER_CANCELED": kind = .interrupted
            // It stopped before a step that is the user's to take.
            case let reason where reason.hasPrefix("TERMINAL_STEP") || reason.hasPrefix("HALTED"): kind = .needsUser
            default: kind = .done("", goesOn: root["fullyIdle"] as? Bool == false)
            }
        default: return nil
        }
    }
}

nonisolated extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}

/// Whether a conversation of Antigravity's waits for its user, which no hook says: a step of it stands at "waiting" in its own
/// record. Looked at only as the record is written to while it works; between writes it costs nothing.
nonisolated final class AntigravityWatch: @unchecked Sendable {
    /// `CORTEX_STEP_STATUS_WAITING`.
    private static let waiting: Int32 = 9
    private static let queue = DispatchQueue(label: "com.davidvarga.notchisland.antigravity", qos: .utility)
    /// Seconds writes are gathered for before a look.
    private static let pause = 0.6

    private let path: String
    private let tell: @Sendable (Bool) -> Void
    private var source: (any DispatchSourceFileSystemObject)?
    private var isDue = false, isWaiting = false, isStopped = false

    /// The record beside a conversation's transcript: `<root>/brain/<id>/…` → `<root>/conversations/<id>.db`.
    static func record(transcript: String, conversation: String) -> String? {
        guard let range = transcript.range(of: "/brain/\(conversation)/") else { return nil }
        return transcript[..<range.lowerBound] + "/conversations/\(conversation).db"
    }

    /// `tell`: it began to wait, or goes on; on a queue of its own.
    init(path: String, tell: @escaping @Sendable (Bool) -> Void) {
        (self.path, self.tell) = (path, tell)
        Self.queue.async { [self] in follow(tries: 5) }
    }

    func stop() {
        Self.queue.async { [self] in
            isStopped = true
            source?.cancel()
            source = nil
        }
    }

    private func follow(tries: Int) {
        guard !isStopped else { return }
        let fd = open(path + "-wal", O_EVTONLY)
        guard fd >= 0 else {
            // The record is made a moment after the turn begins.
            if tries > 0 { Self.queue.asyncAfter(deadline: .now() + 2, qos: .utility, flags: []) { [weak self] in self?.follow(tries: tries - 1) } }
            return
        }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .extend, .delete, .rename], queue: Self.queue)
        source.setEventHandler { [weak self] in self?.written() }
        source.setCancelHandler { close(fd) }
        self.source = source
        source.resume()
        look()
    }

    private func written() {
        if let data = source?.data, !data.isDisjoint(with: [.delete, .rename]) {
            source?.cancel()
            source = nil
            follow(tries: 5)
            return
        }
        guard !isDue else { return }
        isDue = true
        Self.queue.asyncAfter(deadline: .now() + Self.pause) { [weak self] in self?.look() }
    }

    private func look() {
        isDue = false
        guard !isStopped else { return }
        let now = Self.waits(path)
        guard now != isWaiting else { return }
        isWaiting = now
        tell(now)
    }

    static func waits(_ path: String) -> Bool {
        var database: OpaquePointer?, statement: OpaquePointer?
        defer { sqlite3_finalize(statement); sqlite3_close(database) }
        guard sqlite3_open_v2(path, &database, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return false }
        sqlite3_busy_timeout(database, 100)
        guard sqlite3_prepare_v2(database, "SELECT status FROM steps ORDER BY idx DESC LIMIT 6", -1, &statement, nil) == SQLITE_OK else { return false }
        while sqlite3_step(statement) == SQLITE_ROW { if sqlite3_column_int(statement, 0) == waiting { return true } }
        return false
    }
}
