import Foundation

/// Settings ▸ AI Live Activities, and Live Activities ▸ Questions From Apps. One switch for all agents, on from the beginning, and nothing to connect:
/// each is connected by the app itself as soon as it is on this Mac (`AgentCenter.connect`) – hooks go into the agents' settings
/// (`ClaudeSettingsFile`), T3 Code is paired with (`T3Links`), other apps are looked at through Accessibility (`WaitingApps`) once that is allowed.
nonisolated struct AgentSettings: Codable, Sendable, Equatable {
    /// Coding agents at the notch: Claude Code, Codex, Antigravity, Vibe and T3 Code.
    var isOn = true
    /// Those whose user took the hooks out of the agent's own settings: left alone until they are connected again in Settings, or the switch is
    /// turned on anew.
    var takenOut: Set<AgentMaker> = []
    /// The same for T3 Code: its user took the app's link back there.
    var t3TakenOut = false
    /// Switched off by themselves on their tiles (asked for, Dec 26): nothing of theirs is shown or asked here. Their hooks stay in, or Codex
    /// would have to be let in anew each time.
    var quiet: Set<AgentMaker> = []
    var t3Quiet = false
    /// Its hooks have been let in there (Codex asks about new ones): it says so itself (`CodexTrust`), or has spoken since.
    var codexHeard = false
    /// Whose hooks are in place: an agent that is not on this Mac yet is not in here.
    var hooked: Set<AgentMaker> = []
    /// This Mac's T3 Code, once paired with (`T3Links`): the threads it runs, and with it those of the machines its app is connected to
    /// (`T3Others`). It stays in it, unheard, while the switch is off.
    var t3: [T3Link] = []
    /// Other apps' questions, waiting behind other windows.
    var apps = true
    /// The agents beside the notch: at work, waiting, or done and not looked at yet.
    var showsWorking = true
    /// Those at work too (a gray dot); else only what waits for the user or is ready for them.
    var showsBusy = true
    /// Each app's icon; else only the one that needs its user most.
    var showsSeveral = true
    /// Outside what goes on at the notch — the music, a timer, a call; else that keeps the place, unless an agent waits.
    var besideMusic = true
    /// A row for each under the open panel's widgets, and in it what the agent said last and, for T3 Code's, the machine it runs on.
    var showsRows = true
    var showsSaid = true
    var showsMachine = true
    /// What they ask comes to the notch; else a yellow dot, and they are answered where they run.
    var asksHere = true
    /// A notice as a turn ends.
    var saysDone = true
    /// Seconds an agent's question stays down before it waits beside the notch, and another app's.
    var duration: Double = 12
    var appsDuration: Double = 12

    /// The agent is to be connected.
    subscript(maker: AgentMaker) -> Bool { isOn && !takenOut.contains(maker) }
    var wantsT3: Bool { isOn && !t3TakenOut && !t3Quiet }
    /// Whose icon it goes by decides: Claude Code at work in T3 Code is T3's.
    func isQuiet(_ brand: AgentBrand) -> Bool {
        brand == .t3 ? t3Quiet : quiet.contains { AgentBrand($0) == brand }
    }
    /// The servers listened to.
    var t3Heard: [T3Link] { wantsT3 ? t3 : [] }
    /// Agents that speak through hooks, and have them.
    var hasHooks: Bool { AgentMaker.allCases.contains { self[$0] && hooked.contains($0) } }

    static let durations: ClosedRange<Double> = 4...30

    init() {}

    /// Until 0.9.6 and a little after it each agent had a switch of its own.
    private enum OldKeys: String, CodingKey { case isOn, codex, antigravity, vibe, t3Here }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self), d = AgentSettings()
        if c.contains(.takenOut) {
            isOn = try c.decodeIfPresent(Bool.self, forKey: .isOn) ?? d.isOn
            takenOut = Set(try c.decodeIfPresent([String].self, forKey: .takenOut)?.compactMap(AgentMaker.init) ?? [])
            t3TakenOut = try c.decodeIfPresent(Bool.self, forKey: .t3TakenOut) ?? d.t3TakenOut
        } else {
            // Any of them on: all are. Only one who had turned off every one there was has them off.
            let old = try decoder.container(keyedBy: OldKeys.self)
            let known = try [OldKeys.isOn, .codex, .antigravity, .vibe, .t3Here].compactMap { try old.decodeIfPresent(Bool.self, forKey: $0) }
            isOn = known.isEmpty || known.contains(true)
        }
        quiet = Set(try c.decodeIfPresent([String].self, forKey: .quiet)?.compactMap(AgentMaker.init) ?? [])
        t3Quiet = try c.decodeIfPresent(Bool.self, forKey: .t3Quiet) ?? d.t3Quiet
        codexHeard = try c.decodeIfPresent(Bool.self, forKey: .codexHeard) ?? d.codexHeard
        // (Before they were noted, a switch was on only with its hooks in.)
        hooked = try c.decodeIfPresent([String].self, forKey: .hooked).map { Set($0.compactMap(AgentMaker.init)) } ?? Self.hookedBefore(decoder)
        // (A link could once be pasted from another machine's.)
        t3 = try (c.decodeIfPresent([T3Link].self, forKey: .t3) ?? d.t3).filter(\.isLocal)
        apps = try c.decodeIfPresent(Bool.self, forKey: .apps) ?? d.apps
        showsWorking = try c.decodeIfPresent(Bool.self, forKey: .showsWorking) ?? d.showsWorking
        showsBusy = try c.decodeIfPresent(Bool.self, forKey: .showsBusy) ?? d.showsBusy
        showsSeveral = try c.decodeIfPresent(Bool.self, forKey: .showsSeveral) ?? d.showsSeveral
        besideMusic = try c.decodeIfPresent(Bool.self, forKey: .besideMusic) ?? d.besideMusic
        // (They went with the ones beside the notch before.)
        showsRows = try c.decodeIfPresent(Bool.self, forKey: .showsRows) ?? showsWorking
        showsSaid = try c.decodeIfPresent(Bool.self, forKey: .showsSaid) ?? d.showsSaid
        showsMachine = try c.decodeIfPresent(Bool.self, forKey: .showsMachine) ?? d.showsMachine
        asksHere = try c.decodeIfPresent(Bool.self, forKey: .asksHere) ?? d.asksHere
        saysDone = try c.decodeIfPresent(Bool.self, forKey: .saysDone) ?? d.saysDone
        duration = Self.clamped(try c.decodeIfPresent(Double.self, forKey: .duration) ?? d.duration)
        // (One setting for both before.)
        appsDuration = Self.clamped(try c.decodeIfPresent(Double.self, forKey: .appsDuration) ?? duration)
    }

    private static func hookedBefore(_ decoder: any Decoder) throws -> Set<AgentMaker> {
        let old = try decoder.container(keyedBy: OldKeys.self)
        return Set([(OldKeys.isOn, AgentMaker.claude), (.codex, .codex), (.antigravity, .antigravity)].filter { (try? old.decodeIfPresent(Bool.self, forKey: $0.0)) == true }.map(\.1))
    }

    private static func clamped(_ seconds: Double) -> Double {
        seconds.isFinite ? min(max(seconds, durations.lowerBound), durations.upperBound) : AgentSettings().duration
    }
}

/// Made-up agents (`demo/agent`): nothing is behind them, and what is pressed on them goes nowhere.
nonisolated enum AgentDemo: String, Sendable, CaseIterable {
    case working, several, many, t3, command, edit, long, tool, question, plan, queue, done, failed, needs, codex, app

    static let project = "weather-app"
    /// Settings' picture of the rows.
    static var rows: [AgentSession] { AgentDemo.t3.sessions(now: .now) }

    /// What is at work, waits or is done while it is shown.
    func sessions(now: Date) -> [AgentSession] {
        func session(_ id: String, _ brand: AgentBrand, _ state: AgentSession.State, _ title: String, _ said: String, _ minutes: Double, mind: String? = nil, machine: String? = nil) -> AgentSession {
            AgentSession(id: id, project: Self.project, title: title, said: said, state: state, since: now.addingTimeInterval(-minutes * 60),
                         ended: state.isOver ? now : nil, brand: brand, mind: mind, machine: machine)
        }
        let one = session("demo", self == .codex ? .codex : .claude, .working, "Show the rain on the map", "The tiles load now; next come the colors", 2.2)
        switch self {
        case .app: return []
        case .several:
            return [one, session("demo1", .codex, .done, "Speed up the forecast", "The forecast now opens twice as fast", 9),
                    session("demo2", .antigravity, .asks, "New wind icons", "Which of the three sets should I use?", 4)]
        case .many:
            return AgentDemo.several.sessions(now: now) + [session("demo3", .t3, .working, "Tidy up the settings", "Reading the settings page", 1, mind: "Gemini", machine: "Studio-PC"),
                                                           session("demo4", .claude, .working, "Translate the alerts", "Half of them are done", 6)]
        case .t3:
            return [session("demo", .t3, .asks, "Show the rain on the map", "Which colors should heavy rain have?", 2.2, mind: "Gemini", machine: "Studio-PC"),
                    session("demo1", .t3, .working, "Speed up the forecast", "Measuring how long it takes now", 9, mind: "ChatGPT", machine: AgentHost.thisMac),
                    session("demo2", .claude, .done, "New wind icons", "The icons are drawn, in light and dark", 4)]
        case .done, .failed, .needs:
            let state: AgentSession.State = self == .done ? .done : self == .failed ? .failed : .asks
            return [session("demo", .claude, state, "Show the rain on the map", self == .failed ? AgentEvent.failure("rate_limit") : "The map shows rain for a week, and every test passes.", 4.2)]
        default: return [one]
        }
    }

    var requests: [AgentRequest] {
        switch self {
        case .command: [Self.request("Bash", ["command": "npm run build && npm test", "description": "Build the app and run its tests"])]
        case .edit:
            [Self.request("Edit", ["file_path": NSHomeDirectory() + "/Projects/weather-app/src/forecast.ts",
                                   "old_string": "const days = 5;\nreturn forecast.slice(0, days);", "new_string": "const days = settings.days;\nreturn forecast.slice(0, days);"])]
        case .long:
            [Self.request("Bash", ["command": (1...60).map { "echo \"Step \($0) of the made-up script, long enough to be broken over more than one line of the card\"" }.joined(separator: "\n"),
                                   "description": "Run every step of the release script, one after the other, and stop at the first that fails", "run_in_background": true])]
        case .tool: [Self.request("mcp__tracker__create_issue", ["title": "Rain icon is missing", "labels": ["bug", "icons"], "priority": 2])]
        case .question:
            [Self.request("AskUserQuestion", ["questions": [["question": "Which units should the forecast use?", "options": [
                ["label": "Celsius", "description": "As most of the world has it"], ["label": "By the Mac's region", "description": "Follows Language & Region"]]]]])]
        case .plan: [Self.request("ExitPlanMode", ["plan": "1. Read the days from Settings\n2. Show a week at most\n3. Test an empty forecast"])]
        case .queue: AgentDemo.command.requests + AgentDemo.edit.requests + AgentDemo.tool.requests
        case .codex:
            [AgentRequest(["tool_name": "Bash", "tool_input": ["command": "git push origin forecast-week", "description": "Push the finished branch?"]],
                          maker: .codex, session: "demo", agent: nil, project: Self.project)!]
        case .app:
            [WaitingQuestion(pid: 0, app: "Weather Studio", headline: "“Weather Studio” would like to use your location", texts: ["Your location shows the forecast where you are."],
                             buttons: ["Allow Once", "Allow While Using App", "Don’t Allow"], origin: .window).request]
        default: []
        }
    }

    private static func request(_ tool: String, _ input: [String: Any]) -> AgentRequest {
        AgentRequest(["tool_name": tool, "tool_input": input], session: "demo", agent: nil, project: project)!
    }
}
