import Foundation
import Testing
@testable import NotchIslandKit

/// Agents are connected by the app itself (`AgentCenter.connect`), here in folders of the test's own.
@MainActor @Suite struct AgentConnectTests {
    private final class Place {
        let root = FileManager.default.temporaryDirectory.appending(path: "connect-\(UUID().uuidString)", directoryHint: .isDirectory)
        let suite = "connect-" + UUID().uuidString
        let model: AppModel
        let center = AgentCenter()

        init(app: Bool = true) throws {
            model = AppModel(preferences: Preferences(defaults: try #require(UserDefaults(suiteName: suite))))
            // This Mac's own T3 is not to be asked for a link by a test, not even as the switch is turned: there is one, and it is not listened to.
            model.preferences.agents.t3 = [T3Link(id: "none", name: "None", origin: URL(string: "http://127.0.0.1:1")!, isLocal: true)]
            (model.preferences.agents.t3TakenOut, model.preferences.agents.apps) = (true, false)
            center.model = model
            useHooks(app: app, helper: root.appending(path: ClaudeHooks.helperName))
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: center.hooks.helper.path, contents: Data(), attributes: [.posixPermissions: 0o755])
        }

        deinit {
            try? FileManager.default.removeItem(at: root)
            UserDefaults.standard.removePersistentDomain(forName: suite)
        }

        /// The test's folders in the place of the user's. (`AgentCenter.stop` forgets them.)
        func useHooks(app: Bool = true, helper: URL) {
            center.hooks.isTheApp = { app }
            center.hooks.file = { [root] maker in
                let folder = root.appending(path: maker.rawValue, directoryHint: .isDirectory)
                return ClaudeSettingsFile(maker: maker, folder: maker == .antigravity ? folder.appending(path: "config", directoryHint: .isDirectory) : folder)
            }
            center.hooks.helper = helper
        }

        var agents: AgentSettings { model.preferences.agents }
        /// The agent comes to this Mac.
        func add(_ maker: AgentMaker) throws { try FileManager.default.createDirectory(at: root.appending(path: maker.rawValue), withIntermediateDirectories: true) }
        func commands(_ maker: AgentMaker) throws -> Int { try center.hooks.file(maker).commands().count }
    }

    /// On from the beginning: what is on this Mac is connected at once, the rest as soon as it is.
    @Test func whatIsOnIsConnectedByItself() throws {
        let place = try Place()
        try place.add(.claude)
        place.center.connect()
        #expect(place.agents.hooked == [.claude] && place.agents.hasHooks && place.center.problems == [.codex: .notFound, .antigravity: .notFound, .vibe: .notFound])
        #expect(try place.commands(.claude) == ClaudeHooks.events(.claude).count)
        #expect(AgentMaker.allCases.allSatisfy { place.agents[$0] })
        try place.add(.codex)
        try place.add(.antigravity)
        try place.add(.vibe)
        place.center.connect()
        #expect(place.agents.hooked == Set(AgentMaker.allCases) && place.center.problems.isEmpty)
        #expect(try place.commands(.codex) > 0 && place.commands(.antigravity) > 0 && place.commands(.vibe) == VibeHooks.events.count)
    }

    /// One switch: off, the hooks leave every agent, and none is put in as one comes to this Mac; on, all are in at once.
    @Test func oneSwitchTurnsThemAll() throws {
        let place = try Place()
        try place.add(.claude)
        try place.add(.codex)
        place.center.connect()
        #expect(place.agents.hooked == [.claude, .codex])
        place.center.turn(false)
        #expect(!place.agents.isOn && place.agents.hooked.isEmpty && !place.agents.hasHooks && place.center.problems.isEmpty)
        #expect(try place.commands(.claude) == 0 && place.commands(.codex) == 0)
        try place.add(.vibe)
        place.center.connect()
        #expect(try place.agents.hooked.isEmpty && place.commands(.vibe) == 0)
        place.center.turn(true)
        #expect(place.agents.isOn && place.agents.hooked == [.claude, .codex, .vibe] && place.center.problems == [.antigravity: .notFound])
        #expect(try place.commands(.claude) > 0 && place.commands(.codex) > 0 && place.commands(.vibe) > 0)
    }

    /// Codex runs only what its user trusted as it stands. The app somewhere else, its hooks lead there and are not trusted any more: Settings asks
    /// for it again. (Dec 26: the app moved, Codex was silent at the notch, and nothing said why.)
    @Test func codexHasToLetItInAgainOnceItsHooksChanged() throws {
        let place = try Place()
        try place.add(.codex)
        place.center.connect()
        place.model.preferences.agents.codexHeard = true
        // Looked at again, nothing changed.
        place.center.model = nil
        place.center.start(place.model)
        #expect(place.agents.codexHeard)
        place.center.stop()
        // `stop` leaves the hooks as at the beginning.
        let moved = place.root.appending(path: "Moved", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: moved, withIntermediateDirectories: true)
        let helper = moved.appending(path: ClaudeHooks.helperName)
        FileManager.default.createFile(atPath: helper.path, contents: Data(), attributes: [.posixPermissions: 0o755])
        place.useHooks(helper: helper)
        place.center.start(place.model)
        #expect(!place.agents.codexHeard && place.agents.hooked == [.codex])
        #expect(try place.center.hooks.file(.codex).commands().allSatisfy { $0.contains("/Moved/") })
        place.center.stop()
    }

    /// Codex keeps what its user trusted: switched off and on again, the same hooks are trusted still, and nothing is to be done. (Dec 26: Settings
    /// asked for it all the same.) Another command, or one switched off in Codex, is not. The fingerprint as Codex takes it.
    @Test func whatCodexTrustsIsReadFromIt() throws {
        #expect(CodexTrust.fingerprint(event: "stop", matcher: nil, command: "[ -x '/a b/x' ] && exec '/a b/x' tell --codex; exit 0", timeout: nil) == "sha256:3a4a2079ce055f5e626c6845e52882862c381189361d075986f1ff694d40c2b6")
        #expect(CodexTrust.fingerprint(event: "post_tool_use", matcher: "mcp__.*", command: "é", timeout: 5) == "sha256:afe5ecd4b5742de9faf6feab098071a649129fc57b75e89175825a6e9b0c0cac")
        let place = try Place(), file = place.center.hooks.file(.codex), config = file.folder.appending(path: "config.toml")
        try place.add(.codex)
        // Something of its user's own stands before the app's.
        try Data(#"{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"true"}]}]}}"#.utf8).write(to: file.url)
        place.center.connect()
        #expect(place.agents.hooked == [.codex] && !place.agents.codexHeard)
        let command = { ClaudeHooks.command(helper: place.center.hooks.helper.path, asks: $0, maker: .codex) }
        let entry = { (event: String, at: Int, asks: Bool, timeout: Int?) in
            "[hooks.state.\"\(file.url.path):\(event):\(at):0\"]\ntrusted_hash = \"\(CodexTrust.fingerprint(event: event, matcher: nil, command: command(asks), timeout: timeout)!)\"\n"
        }
        let most = "model = \"x\"\n\n[hooks.state]\n\n" + entry("user_prompt_submit", 0, false, nil) + entry("permission_request", 0, true, 200) + entry("post_tool_use", 0, false, nil) + entry("interrupt", 0, false, nil)
        try Data(most.utf8).write(to: config)
        place.center.connect()
        #expect(!place.agents.codexHeard, "One is not trusted yet")
        try Data((most + entry("stop", 1, false, nil) + "enabled = false\n").utf8).write(to: config)
        place.center.connect()
        #expect(!place.agents.codexHeard, "One is switched off there")
        try Data((most + entry("stop", 1, false, nil)).utf8).write(to: config)
        place.center.connect()
        #expect(place.agents.codexHeard)
        place.center.turn(false)
        #expect(!place.agents.codexHeard)
        place.center.turn(true)
        #expect(place.agents.hooked == [.codex] && place.agents.codexHeard)
    }

    /// Taken out of the agent's settings by hand, once they were in: they are not put back, and the other agents stay as they are.
    @Test func whatItsUserTookOutStaysOut() throws {
        let place = try Place(), file = place.center.hooks.file(.claude)
        try place.add(.claude)
        try place.add(.codex)
        place.center.connect()
        try Data("{}".utf8).write(to: file.url)
        // As the app starts.
        place.center.model = nil
        place.center.start(place.model)
        #expect(place.agents.isOn && place.agents.takenOut == [.claude] && !place.agents[.claude] && place.agents[.codex] && place.agents.hooked == [.codex])
        place.center.connect()
        #expect(try place.commands(.claude) == 0)
        #expect(try JSONDecoder().decode(AgentSettings.self, from: JSONEncoder().encode(place.agents)) == place.agents)
        // Its button in Settings.
        place.center.putBack(.claude)
        #expect(place.agents.takenOut.isEmpty && place.agents.hooked == [.claude, .codex])
        #expect(try place.commands(.claude) > 0)
        place.center.stop()
    }

    /// The switch turned on anew connects all, also one that was taken out by hand.
    @Test func turnedOnAnewItConnectsAll() throws {
        let place = try Place()
        try place.add(.claude)
        place.model.preferences.agents.takenOut = [.claude, .codex]
        place.center.connect()
        #expect(try place.commands(.claude) == 0)
        place.center.turn(false)
        #expect(place.agents.takenOut == [.claude, .codex])
        place.center.turn(true)
        #expect(place.agents.takenOut.isEmpty && !place.agents.t3TakenOut && place.agents.hooked == [.claude])
    }

    /// A file of an agent's that cannot be read is left as it is, and tried again.
    @Test func whatCannotBeReadIsLeftAlone() throws {
        let place = try Place(), file = place.center.hooks.file(.claude)
        try place.add(.claude)
        try Data("{ // mine\n}".utf8).write(to: file.url)
        place.center.connect()
        #expect(place.agents.isOn && place.agents.hooked.isEmpty && place.center.problems[.claude] == .unreadable)
        #expect(try String(contentsOf: file.url, encoding: .utf8) == "{ // mine\n}")
        try Data("{}".utf8).write(to: file.url)
        place.center.connect()
        #expect(place.agents.hooked == [.claude] && place.center.problems[.claude] == nil)
    }

    /// A test, or a copy of the app under another name, puts nothing into anybody's settings by itself.
    @Test func onlyTheAppItselfDoesSo() throws {
        let place = try Place(app: false)
        try place.add(.claude)
        place.center.connect()
        #expect(place.agents.hooked.isEmpty)
        #expect(try place.commands(.claude) == 0)
        #expect(!AgentCenter().hooks.isTheApp())
    }
}
