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
