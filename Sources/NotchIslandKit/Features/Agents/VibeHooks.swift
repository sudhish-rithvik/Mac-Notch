import Foundation

/// Mistral Vibe's hooks (its app and `vibe` in a terminal read the same `~/.vibe/hooks.toml`): tables of the app's own at the end of the
/// file, taken out again one by one. Vibe waits for a hook, shows whatever it writes and warns of one that fails: these write nothing and
/// always end well. It reads them as a chat is opened, and has no question about new ones.
///
/// None of them can answer a permission: a question is only told of, and answered in Vibe.
nonisolated enum VibeHooks {
    private struct Hook {
        var type: String
        /// `main`: the agent the user talks to, none of those it sends out.
        var match: String?
    }
    private static let hooks = [
        Hook(type: "pre_agent", match: "main"), Hook(type: "post_tool"),
        Hook(type: "notification", match: "re:approval_requested|question_asked|turn_failed"),
        Hook(type: "post_agent", match: "main"), Hook(type: "session_end"),
    ]
    static let events = hooks.map(\.type)
    static let start = "# NotchIsland (Settings > AI Live Activities). Switched off there, these are taken out."
    /// As it was written before.
    private static let older = ["Live Activities > Coding Agents", "Coding Agents"].map { "# NotchIsland (Settings > \($0)). Switched off there, these are taken out." }
    /// Seconds a hook may take before Vibe goes on without it.
    static let timeout = 10

    static func command(helper: String) -> String {
        let path = ClaudeHooks.quoted(helper)
        return "[ -x \(path) ] && exec \(path) tell --vibe; exit 0"
    }

    static func adding(helper: String, to text: String) throws(ClaudeHooks.Problem) -> String {
        var text = try removing(from: text)
        guard takesTables(text) else { throw .unreadable }
        if !text.isEmpty { text += text.hasSuffix("\n") ? "\n" : "\n\n" }
        let tables = hooks.map { hook in
            (["[[hooks]]", "name = \"notchisland-\(hook.type)\"", "type = \"\(hook.type)\""] + (hook.match.map { ["match = \"\($0)\""] } ?? [])
                + ["command = \(written(command(helper: helper)))", "timeout = \(timeout)"]).joined(separator: "\n")
        }
        return text + start + "\n" + tables.joined(separator: "\n\n") + "\n"
    }

    static func removing(from text: String) throws(ClaudeHooks.Problem) -> String {
        var lines = text.components(separatedBy: "\n"), found = false, at = 0
        while at < lines.count {
            if lines[at] == start || older.contains(lines[at]) {
                found = true
                lines.remove(at: at)
                // The empty line before it came with it.
                if at > 0, lines[at - 1].isEmpty { lines.remove(at: at - 1); at -= 1 }
            } else if let table = table(lines, at), lines[table].contains(where: isOurs) {
                found = true
                lines.removeSubrange(table)
                if at < lines.count, lines[at].isEmpty { lines.remove(at: at) }
            } else {
                at += 1
            }
        }
        guard found else { return text }
        while lines.count > 1, lines.last?.isEmpty == true, lines[lines.count - 2].isEmpty { lines.removeLast() }
        if let last = lines.last, !last.isEmpty { lines.append("") }
        return lines == [""] ? "" : lines.joined(separator: "\n")
    }

    static func commands(in text: String) throws(ClaudeHooks.Problem) -> [String] {
        text.components(separatedBy: "\n").compactMap(command).filter(ClaudeHooks.isOurs)
    }

    /// A `[[hooks]]` table's lines, from its head to the first that is none of its values.
    private static func table(_ lines: [String], _ at: Int) -> Range<Int>? {
        guard lines[at].trimmingCharacters(in: .whitespaces) == "[[hooks]]" else { return nil }
        let end = lines[(at + 1)...].firstIndex { $0.wholeMatch(of: /\s*[A-Za-z0-9_-]+\s*=.*/) == nil } ?? lines.count
        return at..<end
    }

    private static func isOurs(_ line: String) -> Bool { command(line).map(ClaudeHooks.isOurs) ?? false }

    /// The command on a line written as `written` writes it.
    private static func command(_ line: String) -> String? {
        guard let text = line.wholeMatch(of: /\s*command\s*=\s*(".*")\s*/)?.1 else { return nil }
        // (JSON's strings are TOML's, too.)
        return (try? JSONSerialization.jsonObject(with: Data(text.utf8), options: .fragmentsAllowed)) as? String
    }

    /// Tables can be put after what is there: `hooks` is not written as one list, or as a table of its own, already.
    private static func takesTables(_ text: String) -> Bool {
        !text.components(separatedBy: "\n").contains { $0.wholeMatch(of: /\s*("hooks"|'hooks'|hooks)\s*(=|\.).*|\s*\[\s*("hooks"|'hooks'|hooks)\s*\].*/) != nil }
    }

    private static func written(_ text: String) -> String {
        if case .raw(let raw) = JSONPiece.string(text) { raw } else { "\"\"" }
    }
}

nonisolated extension AgentEvent {
    /// What Vibe tells of itself, in its own words.
    init?(vibe root: [String: Any]) {
        guard let name = root["hook_event_name"] as? String, let own = root["session_id"] as? String, !own.isEmpty else { return nil }
        // Vibe itself says which one the user talks to only for the turn's beginning and end; another one's is of the one it came from
        // (or it was split off from that: `AgentRecords.fill` looks it up).
        let isTurn = ["pre_agent", "post_agent"].contains(name), parent = isTurn ? nil : (root["parent_session_id"] as? String)?.nonEmpty
        let folder = root["cwd"] as? String ?? ""
        self.init(session: parent ?? own, agent: parent == nil ? nil : own, project: Self.project(folder == NSHomeDirectory() ? "" : folder, else: AgentMaker.vibe.name),
                  kind: .began, maker: .vibe)
        transcript = root["transcript_path"] as? String
        switch name {
        case "pre_agent":
            if root["input_kind"] as? String ?? "user" == "user" { asked = (root["prompt"] as? String).map { AgentText.gist($0, most: 80) } }
        case "post_tool":
            guard let tool = root["tool_name"] as? String else { return nil }
            kind = .used(signature: tool)
        case "post_agent":
            let text = AgentText.gist(root["response_text"] as? String ?? "")
            kind = .done(text, goesOn: false)
            said = text.nonEmpty
        case "session_end": kind = .closed
        case "notification":
            switch root["notification_type"] as? String ?? "" {
            case "approval_requested", "question_asked": kind = .needsUser
            case "turn_failed": kind = .failed(Self.vibeFailure(root["message"] as? String ?? ""))
            default: return nil
            }
        default: return nil
        }
    }

    /// "Vibe's turn failed: Rate limit exceeded" → what comes after it, a line at most.
    private static func vibeFailure(_ message: String) -> String {
        let text = message.split(separator: "\n").first.map(String.init) ?? ""
        let start = "Vibe's turn failed: "
        return AgentText.gist(text.hasPrefix(start) ? String(text.dropFirst(start.count)) : text).nonEmpty ?? failure("")
    }
}

/// What Vibe keeps of a chat in its folder (`transcript_path`), in the small file its list of chats is made from. Not documented: without
/// it a chat goes by what it was asked.
nonisolated struct VibeRecord: Equatable {
    var title: String?
    /// Nothing is under way.
    var isIdle = false
    /// Milliseconds since 1970.
    var changed = 0.0
    /// The chat the user talks in: itself, but for an agent that was sent out.
    var root: String?

    init?(folder: String) {
        guard let data = FileManager.default.contents(atPath: folder + "/listing-summary.json"),
              let entry = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["entry"] as? [String: Any],
              let session = entry["session"] as? [String: Any] else { return nil }
        title = (session["title"] as? String).map(AgentRecords.name)?.nonEmpty
        isIdle = (session["status"] as? [String: Any])?["type"] as? String == "idle"
        changed = (session["updatedAt"] as? NSNumber)?.doubleValue ?? 0
        root = session["rootSessionId"] as? String
    }
}

/// What no hook of Vibe's says of a chat at work: that it was stopped by its user, and that a question was answered whose tool takes its
/// time. Both are in the chat's folder at once. Nothing is read but when something is written there, and it costs nothing in between.
nonisolated final class VibeWatch: @unchecked Sendable {
    enum Sign: Sendable { case stopped, goesOn }

    private static let queue = DispatchQueue(label: "com.davidvarga.notchisland.vibe", qos: .utility)
    /// Seconds writes are gathered for before a look.
    private static let pause = 0.6
    /// Seconds the hooks of a turn that came to its own end have to say so.
    private static let grace = 1.2

    private let folder: String
    private let began: Double
    private let tell: @Sendable (VibeWatch, Sign) -> Void
    private var changes: (any DispatchSourceFileSystemObject)?
    private var answer: (any DispatchSourceFileSystemObject)?
    private var isDue = false, isStopped = false

    /// `tell`: on a queue of its own.
    init(folder: String, began: Date = Date(), tell: @escaping @Sendable (VibeWatch, Sign) -> Void) {
        (self.folder, self.began, self.tell) = (folder, began.timeIntervalSince1970 * 1000, tell)
        Self.queue.async { [self] in
            guard !isStopped else { return }
            changes = Self.source(folder) { [weak self] in self?.written() }
        }
    }

    /// The chat, or one it sent out (`folder`), has asked something: the next thing it writes down is that it was answered.
    func asked(in folder: String) {
        Self.queue.asyncAfter(deadline: .now() + Self.pause) { [weak self] in
            guard let self, !isStopped else { return }
            let journal = folder + "/journal"
            guard let last = try? FileManager.default.contentsOfDirectory(atPath: journal).filter({ $0.hasSuffix(".jsonl") }).max() else { return }
            answer?.cancel()
            answer = Self.source(journal + "/" + last) { [weak self] in
                guard let self, let source = answer else { return }
                source.cancel()
                answer = nil
                tell(self, .goesOn)
            }
        }
    }

    func stop() {
        Self.queue.async { [self] in
            isStopped = true
            changes?.cancel()
            answer?.cancel()
            (changes, answer) = (nil, nil)
        }
    }

    private static func source(_ path: String, _ written: @escaping @Sendable () -> Void) -> (any DispatchSourceFileSystemObject)? {
        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { return nil }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .extend], queue: queue)
        source.setEventHandler(handler: written)
        source.setCancelHandler { close(fd) }
        source.resume()
        return source
    }

    private func written() {
        guard !isDue else { return }
        isDue = true
        Self.queue.asyncAfter(deadline: .now() + Self.pause) { [weak self] in
            guard let self, isOver else { self?.isDue = false; return }
            Self.queue.asyncAfter(deadline: .now() + Self.grace) { [weak self] in
                guard let self else { return }
                isDue = false
                if isOver { tell(self, .stopped) }
            }
        }
    }

    /// Nothing is under way, by a word that is younger than this turn.
    private var isOver: Bool {
        guard !isStopped, let record = VibeRecord(folder: folder) else { return false }
        return record.isIdle && record.changed > began
    }
}
