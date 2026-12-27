import Foundation

/// What an agent's text and place are called at the notch: words a person wrote or reads, never an ID, a branch or a path.
nonisolated extension AgentText {
    /// The piece of a message that says something: its first line in words, without Markdown's marks, code, tables and tags.
    static func gist(_ text: String, most: Int = 200) -> String {
        var isCode = false, spare = ""
        for raw in untagged(text).split(whereSeparator: \.isNewline) {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") { isCode.toggle(); continue }
            guard !isCode, !trimmed.hasPrefix("|") else { continue }
            let line = plain(trimmed)
            if isInWords(line) { return visible(cut(line, most)) }
            if spare.isEmpty, line.contains(where: { $0.isLetter || $0.isNumber }) { spare = line }
        }
        return visible(cut(spare, most))
    }

    /// A line without links' addresses, emphasis, and a heading's or list's mark.
    private static func plain(_ line: String) -> String {
        line.replacing(/!?\[([^\]]*)\]\([^)]*\)/) { String($0.output.1) }
            .replacing("**", with: "").replacing("__", with: "").replacing("`", with: "")
            .replacing(/^(?:[#>\-*+•\s]+|\d{1,3}[.)]\s+)+/, with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "*_ \t"))
    }

    /// What programs put into a prompt between tags, and a tag alone.
    private static func untagged(_ text: String) -> String {
        // (Long pastes are not searched to their end for a line's worth.)
        String(text.prefix(20_000))
            .replacing(/<([A-Za-z][\w\-]*)[^>\n]*>[\s\S]*?<\/\1>/, with: "")
            .replacing(/<\/?[A-Za-z][\w\-]*[^>\n]*>/, with: "")
            .replacing(/\[(?:Image|Pasted text)[^\]\n]*\]/, with: "")
    }

    /// Not an address, a path, a hash or a lone command: words are most of it.
    private static func isInWords(_ line: String) -> Bool {
        let words = line.split(separator: " ")
        guard !words.isEmpty else { return false }
        let spoken = words.count { word in
            let word = word.trimmingCharacters(in: .punctuationCharacters)
            return !word.isEmpty && word.allSatisfy { $0.isLetter || $0 == "'" || $0 == "’" || $0 == "-" }
        }
        return spoken * 2 >= words.count
    }

    private static func cut(_ line: String, _ most: Int) -> String {
        guard line.count > most else { return line }
        let start = line.prefix(most)
        let end = start.lastIndex(of: " ").flatMap { start.distance(from: start.startIndex, to: $0) > most / 2 ? $0 : nil } ?? start.endIndex
        return start[..<end].trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ",;:"))) + "…"
    }

    /// The folder an agent works in, by the project's name: of a worktree, whose own name says nothing, the project it is of.
    static func project(_ path: String) -> String {
        let parts = path.split(separator: "/").map(String.init)
        for (index, part) in parts.enumerated() where part == "worktrees" && index > 0 && index + 1 < parts.count {
            switch parts[index - 1] {
            // <project>/.claude/worktrees/<name>
            case ".claude" where index > 1: return parts[index - 2]
            // ~/.codex/worktrees/<id>/<project>
            case ".codex" where index + 2 < parts.count: return parts[index + 2]
            // ~/.t3/worktrees/<project>/<branch>
            case ".t3": return parts[index + 1]
            // ~/.vibe/worktrees/<project>-<hash>/<name>
            case ".vibe": return parts[index + 1].replacing(/-[0-9a-f]{6,}$/, with: "")
            default: break
            }
        }
        return parts.last ?? ""
    }
}

/// What an agent's own files say of a session: its name, and what it said last. Read where hooks are heard (the socket's queue),
/// only the end of a file, and while it works no more than every few seconds.
nonisolated final class AgentRecords: @unchecked Sendable {
    /// Seconds between two looks at a session at work.
    static let pause: TimeInterval = 5
    /// Bytes from a record's end that are looked at.
    static let tail: UInt64 = 256 << 10

    private var looked: [String: Date] = [:]
    private var titles: [String: String] = [:]
    /// Of Vibe's sessions that came from another one: the one its user talks in.
    private var roots: [String: String] = [:]
    let codex: URL

    init(codex: URL = ClaudeSettingsFile.user(.codex).folder) { self.codex = codex }

    /// The event with the session's name and last words in it. On one queue.
    func fill(_ event: inout AgentEvent) {
        if event.maker == .vibe { settle(&event) }
        var isDue = true
        if case .used = event.kind { isDue = (looked[event.session].map { Date().timeIntervalSince($0) > Self.pause }) ?? true }
        guard isDue else { event.title = titles[event.session]; return }
        if looked.count > 200 { (looked, titles, roots) = ([:], [:], [:]) }
        looked[event.session] = Date()
        // (Vibe's is a folder.)
        let lines = event.maker == .vibe ? [] : event.transcript.map { Self.lastLines(of: $0) } ?? []
        switch event.maker {
        case .claude:
            if let title = Self.claudeTitle(lines) { titles[event.session] = title }
            if event.said == nil { event.said = Self.claudeSaid(lines) }
        case .codex:
            if let title = Self.codexTitle(Self.lastLines(of: codex.appending(path: "session_index.jsonl").path), event.session) { titles[event.session] = title }
            if event.said == nil { event.said = Self.codexSaid(lines) }
        case .antigravity:
            if event.said == nil { event.said = Self.antigravitySaid(lines) }
        case .vibe:
            if event.agent == nil, let title = event.transcript.flatMap(VibeRecord.init)?.title { titles[event.session] = title }
        }
        event.title = titles[event.session]
    }

    /// Whose an event of Vibe's is that names another session as its parent: that one's, or its own where it was only split off from it.
    private func settle(_ event: inout AgentEvent) {
        guard let own = event.agent else { return }
        if roots[own] == nil { roots[own] = event.transcript.flatMap(VibeRecord.init)?.root }
        if let root = roots[own] { (event.session, event.agent) = (root, root == own ? nil : own) }
        guard event.agent != nil else { return }
        // The end of one it sent out is not its own.
        switch event.kind {
        case .failed, .closed: event.kind = .used(signature: "")
        default: break
        }
    }

    static func lastLines(of path: String) -> [Data] {
        guard let file = FileHandle(forReadingAtPath: path), let end = try? file.seekToEnd() else { return [] }
        defer { try? file.close() }
        guard (try? file.seek(toOffset: end > tail ? end - tail : 0)) != nil, let data = try? file.readToEnd() else { return [] }
        var lines = data.split(separator: UInt8(ascii: "\n")).map { Data($0) }
        if end > tail, !lines.isEmpty { lines.removeFirst() }
        return lines
    }

    private static func object(_ line: Data) -> [String: Any]? { (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] }

    /// The last of the lines with `mark` in them that `read` finds something in.
    private static func last(_ lines: [Data], _ mark: String, _ read: ([String: Any]) -> String?) -> String? {
        let mark = Data(mark.utf8)
        for line in lines.reversed() where line.range(of: mark) != nil {
            if let text = object(line).flatMap(read), !text.isEmpty { return text }
        }
        return nil
    }

    /// The name the user gave it, or the one Claude Code did.
    static func claudeTitle(_ lines: [Data]) -> String? {
        last(lines, "\"custom-title\"") { $0["type"] as? String == "custom-title" ? ($0["customTitle"] as? String).map(name) : nil }
            ?? last(lines, "\"ai-title\"") { $0["type"] as? String == "ai-title" ? (($0["aiTitle"] ?? $0["title"]) as? String).map(name) : nil }
    }

    static func claudeSaid(_ lines: [Data]) -> String? {
        last(lines, "\"assistant\"") { line in
            guard line["type"] as? String == "assistant", line["isSidechain"] as? Bool != true,
                  let content = (line["message"] as? [String: Any])?["content"] as? [[String: Any]] else { return nil }
            return content.last { $0["type"] as? String == "text" }.flatMap { $0["text"] as? String }.map { AgentText.gist($0) }
        }
    }

    static func codexTitle(_ lines: [Data], _ session: String) -> String? {
        last(lines, session) { $0["id"] as? String == session ? ($0["thread_name"] as? String).map(name) : nil }
    }

    static func codexSaid(_ lines: [Data]) -> String? {
        last(lines, "\"agent_message\"") { line in
            guard let payload = line["payload"] as? [String: Any], payload["type"] as? String == "agent_message" else { return nil }
            return (payload["message"] as? String).map { AgentText.gist($0) }
        }
    }

    static func antigravitySaid(_ lines: [Data]) -> String? {
        last(lines, "\"PLANNER_RESPONSE\"") { $0["source"] as? String == "MODEL" ? ($0["content"] as? String).map { AgentText.gist($0) } : nil }
    }

    /// A session's name, in one line.
    static func name(_ text: String) -> String { AgentText.gist(text, most: 80) }
}

/// The chats of Claude's own app: which one is which session, what it is called, and when it was last looked at.
nonisolated enum ClaudeChats {
    static let bundle = "com.anthropic.claudefordesktop"

    struct Chat: Sendable, Equatable {
        var file: URL
        var title: String?
        /// When it was last come to in the app.
        var opened: Date?
        /// When the turn under way began; nil: none is.
        var began: Date?
        /// No other chat was come to since: with the app in front it is what its user sees.
        var isOnScreen = false
    }

    /// A chat at work, for the app that has just been started and heard nothing of it.
    struct AtWork: Sendable, Equatable {
        var session, project: String
        var chat: Chat
    }

    static let folder = URL.applicationSupportDirectory.appending(path: "Claude/claude-code-sessions", directoryHint: .isDirectory)

    /// The chat `session` runs in. Goes through all of the app's (some hundred small files): never on the main thread.
    static func find(_ session: String, in folder: URL = folder) -> Chat? {
        guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil) else { return nil }
        var found: Chat?, latest = Date.distantPast
        for case let file as URL in files where file.pathExtension == "json" && file.lastPathComponent.hasPrefix("local_") {
            guard let chat = read(file) else { continue }
            if let opened = chat.chat.opened { latest = max(latest, opened) }
            if chat.session == session { found = chat.chat }
        }
        if let opened = found?.opened { found?.isOnScreen = opened >= latest }
        return found
    }

    /// Seconds since a chat's file was written in which its turn is believed to go on: the app writes it all along.
    static let fresh: TimeInterval = 15 * 60

    static func atWork(in folder: URL = folder, now: Date = Date()) -> [AtWork] {
        guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.contentModificationDateKey]) else { return [] }
        var all: [AtWork] = []
        for case let file as URL in files where file.pathExtension == "json" && file.lastPathComponent.hasPrefix("local_") {
            guard let written = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, now.timeIntervalSince(written) < fresh,
                  let root = root(file), let session = root["cliSessionId"] as? String, let chat = read(file)?.chat, chat.began != nil else { continue }
            all.append(AtWork(session: session, project: AgentEvent.project(root["cwd"] as? String ?? ""), chat: chat))
        }
        return all.sorted { ($0.chat.began ?? .distantPast) < ($1.chat.began ?? .distantPast) }
    }

    private static func root(_ file: URL) -> [String: Any]? {
        (try? Data(contentsOf: file)).flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
    }

    static func read(_ file: URL) -> (session: String?, chat: Chat)? {
        guard let root = root(file) else { return nil }
        func date(_ key: String) -> Date? { (root[key] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) } }
        return (root["cliSessionId"] as? String,
                Chat(file: file, title: (root["title"] as? String).map(AgentRecords.name).flatMap { $0.isEmpty ? nil : $0 }, opened: date("lastFocusedAt"), began: date("turnOpenAt")))
    }
}
