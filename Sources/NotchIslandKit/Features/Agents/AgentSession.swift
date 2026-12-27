import AppKit

/// Whose agent it is, by its icon and name: the ones heard through hooks, and those T3 Code runs.
nonisolated enum AgentBrand: Hashable, Sendable {
    case claude, codex, antigravity, vibe, cursor, opencode, grok, t3
    /// Another app, which asks something itself.
    case app(pid_t)

    init(_ maker: AgentMaker) {
        self = switch maker {
        case .claude: .claude
        case .codex: .codex
        case .antigravity: .antigravity
        case .vibe: .vibe
        }
    }

    /// T3's own name for it: "claudeAgent", "codex_2".
    init(provider: String) {
        let known: [(String, AgentBrand)] = [("claude", .claude), ("codex", .codex), ("antigravity", .antigravity), ("vibe", .vibe), ("mistral", .vibe), ("cursor", .cursor), ("opencode", .opencode), ("grok", .grok)]
        self = known.first { provider.lowercased().hasPrefix($0.0) }?.1 ?? .t3
    }

    var name: String {
        switch self {
        case .claude: AgentMaker.claude.name
        case .codex: AgentMaker.codex.name
        case .antigravity: AgentMaker.antigravity.name
        case .vibe: AgentMaker.vibe.name
        case .cursor: "Cursor"
        case .opencode: "OpenCode"
        case .grok: "Grok"
        case .t3: "T3 Code"
        case .app: ""
        }
    }

    /// For the log.
    var key: String { if case .app = self { "app" } else { "\(self)" } }

    /// The apps whose icon is the agent's.
    var bundles: [String] {
        switch self {
        case .claude: [ClaudeChats.bundle]
        case .codex: ["com.openai.codex", "com.openai.chat"]
        case .antigravity: ["com.google.antigravity"]
        case .vibe: ["ai.mistral.lechat.desktop"]
        case .cursor: ["com.todesktop.230313mzl4w4u92"]
        case .opencode: ["ai.opencode.desktop"]
        case .grok: ["ai.x.GrokApp"]
        case .t3: [AgentHost.t3Bundle]
        case .app: []
        }
    }
}

/// Whose model thinks for an agent in T3 Code, by the name people know it by: T3 runs them all, and shows them all with its own icon.
nonisolated enum AgentMind {
    private static let known: [(String, String)] = [
        ("claude", "Claude"), ("gpt", "ChatGPT"), ("chatgpt", "ChatGPT"), ("codex", "ChatGPT"), ("gemini", "Gemini"), ("gemma", "Gemma"), ("mistral", "Mistral"),
        ("devstral", "Mistral"), ("codestral", "Mistral"), ("magistral", "Mistral"), ("ministral", "Mistral"), ("grok", "Grok"), ("deepseek", "DeepSeek"),
        ("qwen", "Qwen"), ("kimi", "Kimi"), ("glm", "GLM"), ("llama", "Llama"), ("minimax", "MiniMax"), ("composer", "Cursor"),
    ]

    /// By the model ("gemini-4-neon", "ollama/qwen3:30b"); one nobody has heard of by its own name, none by the agent that T3 runs ("codex_2").
    static func name(model: String, provider: String) -> String? {
        let model = model.split(separator: "/").last.map { $0.lowercased() } ?? ""
        if let name = known.first(where: { model.hasPrefix($0.0) })?.1 {
            // Claude's go by names of their own ("claude-opus-5-6").
            guard name == "Claude", let own = ["opus", "sonnet", "haiku", "fable"].first(where: model.contains) else { return name }
            return name + " " + own.capitalized
        }
        // OpenAI's own: "o3", "o4-mini".
        if model.wholeMatch(of: /o\d.*/) != nil { return "ChatGPT" }
        let agent = AgentBrand(provider: provider)
        if model.isEmpty || ["auto", "default"].contains(model) { return agent == .t3 ? nil : agent == .codex ? "ChatGPT" : agent == .claude ? "Claude" : agent.name }
        return AgentText.visible(String(model.prefix { $0 != ":" }.prefix(24)))
    }

    /// Who is at work in a thread of T3's: "Gemini"; "Gemini and Claude Opus" with one it sent out; "Claude Opus for Gemini" while it only waits for that one.
    static func names(_ thread: T3Session) -> String? {
        let main = name(model: thread.model, provider: thread.provider), sent = thread.helpers.map { name(model: $0.model, provider: $0.provider) }
        guard let first = sent.first else { return main }
        // (One of the same kind as its own is told apart as its agent.)
        let own = first != main && Set(sent).count == 1 ? first : nil
        guard thread.isLeftToThem else {
            guard let main else { return own }
            return switch (sent.count, own) {
            case (1, let own?): String(localized: "\(main) and \(own)")
            case (1, nil): String(localized: "\(main) and its agent")
            case (let count, let own?): String(localized: "\(main) and \(count) \(own) agents")
            case (let count, nil): String(localized: "\(main) and \(count) agents")
            }
        }
        let who = switch (sent.count, own) {
        case (1, let own?): own
        case (1, nil): String(localized: "An agent")
        case (let count, let own?): String(localized: "\(count) \(own) agents")
        case (let count, nil): String(localized: "\(count) agents")
        }
        return main.map { String(localized: "\(who) for \($0)") } ?? who
    }
}

/// A coding agent's session: at work, waiting for its user, or done and not looked at since.
nonisolated struct AgentSession: Equatable, Identifiable, Sendable {
    enum State: Equatable, Sendable {
        case working, asks, done, failed

        var isOver: Bool { self == .done || self == .failed }
        /// What needs the user comes first, then what is ready for them.
        var rank: Int {
            switch self {
            case .asks: 0
            case .failed: 1
            case .done: 2
            case .working: 3
            }
        }
    }

    var id: String
    var project: String
    /// The session's name, or else how the user's message begins.
    var title: String?
    /// A piece of the last thing it said.
    var said: String?
    var state = State.working
    /// nil: it was at work before the app came to know of it.
    var since: Date?
    var ended: Date?
    var host: AgentHost?
    /// By its icon: T3 Code's for whatever runs in it.
    var brand = AgentBrand.claude
    /// In T3 Code: whose model it is ("Gemini").
    var mind: String?
    /// What the one agent it waits for is doing (T3 Code).
    var errand: String?
    /// The machine it runs on, where it may be another one than this Mac (T3 Code).
    var machine: String?
    /// It was open where it runs as it ended (T3 Code): its user has seen it once that app is in front.
    var wasOpen = false

    var asker: String { brand.name }

    /// What it is and where: "Gemini in T3 Code · Studio-PC · weather-app"; for one it sent out, what that does instead of the project.
    func place(withMachine: Bool = true) -> String {
        [mind.map { String(localized: "\($0) in \(asker)") } ?? "", withMachine ? machine ?? "" : "", errand ?? project].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// An app's agents beside the notch: its icon, once however many of them there are, and the dot of the one that needs its user most.
nonisolated struct AgentMark: Equatable, Identifiable, Sendable {
    var brand: AgentBrand
    var state: AgentSession.State
    var count = 1
    var id: AgentBrand { brand }

    /// Beside the notch at most this many; more are counted in the last one's place.
    static let most = 4

    /// One for each app, in the places they had (`before`), a new one after them.
    static func gathered(_ all: [(brand: AgentBrand, state: AgentSession.State)], after before: [AgentMark]) -> [AgentMark] {
        var marks: [AgentMark] = []
        for one in all {
            if let at = marks.firstIndex(where: { $0.brand == one.brand }) {
                marks[at].count += 1
                if one.state.rank < marks[at].state.rank { marks[at].state = one.state }
            } else {
                marks.append(AgentMark(brand: one.brand, state: one.state))
            }
        }
        return before.compactMap { old in marks.first { $0.brand == old.brand } } + marks.filter { new in !before.contains { $0.brand == new.brand } }
    }

    /// Those there is a place for, what needs its user among them; the rest are only counted.
    static func fitted(_ marks: [AgentMark], most: Int = most) -> (shown: [AgentMark], rest: Int) {
        guard marks.count > most, most > 0 else { return (marks, 0) }
        let shown = most == 1 ? 1 : most - 1
        let chosen = Set(marks.enumerated().sorted { ($0.element.state.rank, $0.offset) < ($1.element.state.rank, $1.offset) }.prefix(shown).map(\.element.brand))
        return (marks.filter { chosen.contains($0.brand) }, most == 1 ? 0 : marks.count - shown)
    }
}
