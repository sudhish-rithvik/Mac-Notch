import CryptoKit
import Foundation
import SQLite3
import Testing
@testable import NotchIslandKit

@Suite struct AgentWordsTests {
    @Test(arguments: [
        ("\n## **All tests pass**\n\nI changed `a.ts`.", "All tests pass"),
        ("```swift\nlet a = 1\n```\nThe timer now stops by itself.", "The timer now stops by itself."),
        ("| a | b |\n|---|---|\n1. See [the notes](https://x.y/z) first", "See the notes first"),
        ("/Users/me/app/.claude/worktrees/strange-northcutt-58f94d\nFixed the login page", "Fixed the login page"),
        ("a7b87e5c1\n- Két dolog készült el", "Két dolog készült el"),
        ("<system-reminder>\nnot this\n</system-reminder>\n[Image #1] make it green", "make it green"),
        ("a7b87e5c1", "a7b87e5c1"), ("Ready.", "Ready."), ("", ""),
    ]) func whatSaysSomethingIsShown(_ text: String, _ shown: String) { #expect(AgentText.gist(text) == shown) }

    @Test func aLongOneEndsAtAWord() {
        let short = AgentText.gist(String(repeating: "several words in a row ", count: 20), most: 40)
        #expect(short.count <= 41 && short.hasSuffix("…") && !short.contains(" …"))
    }

    @Test(arguments: [
        ("/Applications/notch app/.claude/worktrees/strange-northcutt-58f94d", "notch app"), ("/Users/me/.codex/worktrees/8f2a/weather", "weather"),
        ("/Users/me/.t3/worktrees/weather/t3code-ab12", "weather"), ("/Users/me/weather", "weather"), ("/Users/me/worktrees", "worktrees"),
    ]) func aWorktreeGoesByItsProject(_ path: String, _ name: String) { #expect(AgentText.project(path) == name) }

    @Test func whatTheRecordsSay() {
        func lines(_ text: String...) -> [Data] { text.map { Data($0.utf8) } }
        let claude = lines(#"{"type":"ai-title","aiTitle":"Older"}"#, #"{"type":"custom-title","customTitle":"Notch agents"}"#,
                           #"{"type":"assistant","message":{"content":[{"type":"text","text":"Reading the **tests**"}]}}"#,
                           #"{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash"}]}}"#)
        #expect(AgentRecords.claudeTitle(claude) == "Notch agents" && AgentRecords.claudeSaid(claude) == "Reading the tests")
        let codex = lines(#"{"id":"c1","thread_name":"First"}"#, #"{"id":"c1","thread_name":"Try the commands"}"#, #"{"id":"c2","thread_name":"Other"}"#)
        #expect(AgentRecords.codexTitle(codex, "c1") == "Try the commands" && AgentRecords.codexTitle(codex, "c3") == nil)
        #expect(AgentRecords.codexSaid(lines(#"{"payload":{"type":"agent_message","message":"Done with it"}}"#)) == "Done with it")
        #expect(AgentRecords.antigravitySaid(lines(#"{"source":"MODEL","type":"PLANNER_RESPONSE","content":"The file is gone"}"#)) == "The file is gone")
    }

    @Test func aChatOfClaudesAppIsFound() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "chats\(UInt32.random(in: 0...9_999_999))/a/b")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"cliSessionId":"s1","title":"One","lastFocusedAt":1000}"#.utf8).write(to: folder.appending(path: "local_1.json"))
        try Data(#"{"cliSessionId":"s2","title":"Two","lastFocusedAt":2000}"#.utf8).write(to: folder.appending(path: "local_2.json"))
        let root = folder.deletingLastPathComponent().deletingLastPathComponent()
        let one = try #require(ClaudeChats.find("s1", in: root)), two = try #require(ClaudeChats.find("s2", in: root))
        #expect(one.title == "One" && !one.isOnScreen && one.opened == Date(timeIntervalSince1970: 1) && two.isOnScreen)
        #expect(ClaudeChats.find("s3", in: root) == nil)
        #expect(ClaudeChats.atWork(in: root).isEmpty)
        // At work before the island was there to hear of it; one left long ago is not.
        let file = folder.appending(path: "local_3.json")
        try Data(#"{"cliSessionId":"s3","title":"Three","cwd":"/a/weather-app","turnOpenAt":3000}"#.utf8).write(to: file)
        let found = ClaudeChats.atWork(in: root)
        #expect(found.map(\.session) == ["s3"] && found.first?.project == "weather-app" && found.first?.chat.began == Date(timeIntervalSince1970: 3))
        #expect(ClaudeChats.atWork(in: root, now: Date().addingTimeInterval(ClaudeChats.fresh + 60)).isEmpty)
    }
}

@Suite struct AntigravityTests {
    private func payload(_ event: String, _ more: [String: Any] = [:], conversation: String = "a1") -> Data {
        let base: [String: Any] = ["hookEventName": event, "conversationId": conversation, "rootConversationId": "a1", "workspacePaths": ["/Users/tester/weather-app"],
                                   "lastUserInput": "Draw new wind icons", "transcriptPath": "/x/brain/a1/.system_generated/logs/transcript_full.jsonl"]
        return try! JSONSerialization.data(withJSONObject: base.merging(more) { $1 })
    }

    @Test func whatItSaysOfItself() throws {
        let began = try #require(AgentEvent(payload("PreInvocation", ["invocationNum": 0]), by: .antigravity))
        #expect(began.kind == .began && began.project == "weather-app" && began.asked == "Draw new wind icons" && began.asker == "Antigravity" && began.agent == nil)
        #expect(AgentEvent(payload("PreInvocation", ["invocationNum": 3]), by: .antigravity)?.kind == .used(signature: "PreInvocation"))
        func stop(_ reason: String) -> AgentEvent.Kind? { AgentEvent(payload("Stop", ["terminationReason": reason, "fullyIdle": true]), by: .antigravity)?.kind }
        #expect(stop("NO_TOOL_CALL") == .done("", goesOn: false) && stop("USER_CANCELED") == .interrupted && stop("HALTED_STEP") == .needsUser && stop("ERROR") == .failed("Stopped by an error"))
        // One it sent out is no session of its own, and its end is not the end.
        let sent = try #require(AgentEvent(payload("Stop", ["terminationReason": "NO_TOOL_CALL"], conversation: "a2"), by: .antigravity))
        #expect(sent.session == "a1" && sent.agent == "a2" && sent.kind == .used(signature: "Stop"))
        #expect(AgentEvent(payload("SessionStart"), by: .antigravity) == nil)
    }

    @Test func itsHooksComeAndGo() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "gemini\(UInt32.random(in: 0...9_999_999))"), helper = folder.appending(path: "NotchIslandAgentHook")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("#!/bin/sh\n".utf8).write(to: helper)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helper.path)
        let file = ClaudeSettingsFile(maker: .antigravity, folder: folder.appending(path: "config"))
        #expect(file.isFound && file.url.path.hasSuffix("/config/hooks.json"))
        try file.install(helper: helper)
        #expect(try file.commands().count == 3 && file.finding(isOn: true, helper: helper) == .asItShouldBe)
        try file.remove()
        #expect(!FileManager.default.fileExists(atPath: file.url.path))
        // Someone else's stay, letter for letter.
        let theirs = "{\n    \"mine\": {\"Stop\": [{\"type\": \"command\", \"command\": \"x.sh\"}]}\n}\n"
        try Data(theirs.utf8).write(to: file.url)
        try file.install(helper: helper)
        let text = try String(contentsOf: file.url, encoding: .utf8)
        let root = try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: [String: Any]])
        #expect(Set(root.keys) == ["mine", "notchisland"] && Set(root["notchisland"]!.keys) == ["PreInvocation", "PostToolUse", "Stop"])
        // Its hook before a tool would allow the tool: never one of ours.
        #expect(!text.contains("PreToolUse") && text.contains("--antigravity; echo '{}'"))
        try file.remove()
        #expect(try String(contentsOf: file.url, encoding: .utf8) == theirs)
    }

    @Test func aStepThatWaitsIsSeen() throws {
        #expect(AntigravityWatch.record(transcript: "/r/brain/a1/.system_generated/logs/t.jsonl", conversation: "a1") == "/r/conversations/a1.db")
        let path = NSTemporaryDirectory() + "steps\(UInt32.random(in: 0...9_999_999)).db"
        var database: OpaquePointer?
        #expect(sqlite3_open(path, &database) == SQLITE_OK)
        defer { sqlite3_close(database) }
        sqlite3_exec(database, "CREATE TABLE steps(idx INTEGER, status INTEGER); INSERT INTO steps VALUES (0, 3), (1, 3)", nil, nil, nil)
        #expect(!AntigravityWatch.waits(path))
        sqlite3_exec(database, "INSERT INTO steps VALUES (2, 9)", nil, nil, nil)
        #expect(AntigravityWatch.waits(path))
        sqlite3_exec(database, "UPDATE steps SET status = 3 WHERE idx = 2", nil, nil, nil)
        #expect(!AntigravityWatch.waits(path) && !AntigravityWatch.waits("/nowhere.db"))
    }
}

@Suite struct T3Tests {
    @Test func itsLinksAreRead() throws {
        let plain = try T3Invite("  https://pc.example.com/pair#token=ABC-1\n")
        #expect(plain == T3Invite(origin: URL(string: "https://pc.example.com")!, token: "ABC-1"))
        #expect(try T3Invite("https://app.t3.codes/pair?host=https%3A%2F%2Fpc.example.com%3A8443#token=ABC") == T3Invite(origin: URL(string: "https://pc.example.com:8443")!, token: "ABC"))
        #expect(try T3Invite("t3code://pair?pairingUrl=https%3A%2F%2Fpc.example.com%2Fpair%23token%3DABC").token == "ABC")
        #expect(try T3Invite("Token: X\nPairing URL: http://192.168.1.20:3773/pair#token=ABC").origin.absoluteString == "http://192.168.1.20:3773")
    }

    @Test func whatIsNoLinkOrNotSafeIsRefused() {
        for text in ["", "hello", "https://pc.example.com/pair", "ftp://a/pair#token=x"] { #expect(throws: T3Invite.Problem.notALink) { try T3Invite(text) } }
        for text in ["http://pc.example.com/pair#token=x", "http://8.8.8.8/pair#token=x", "https://a.b/pair?host=http://evil.example#token=x"] { #expect(throws: T3Invite.Problem.notSafe) { try T3Invite(text) } }
        for host in ["http://127.0.0.1:1", "http://localhost:1", "http://10.1.2.3", "http://100.100.1.1", "http://studio.local"] { #expect(T3Invite.isSafe(URL(string: host)!)) }
    }

    @Test func theProofIsOfThisKeyAndRequest() throws {
        let secret = T3Secret(token: "tok"), text = try secret.proof("POST", URL(string: "https://a.b/oauth/token?x=1#y")!)
        let parts = text.split(separator: ".").map(String.init)
        func bytes(_ part: String) -> Data {
            let plain = part.replacing("-", with: "+").replacing("_", with: "/")
            return Data(base64Encoded: plain + String(repeating: "=", count: (4 - plain.count % 4) % 4))!
        }
        let claims = try #require(try JSONSerialization.jsonObject(with: bytes(parts[1])) as? [String: Any])
        #expect(claims["htu"] as? String == "https://a.b/oauth/token" && claims["htm"] as? String == "POST" && claims["ath"] != nil)
        let key = try P256.Signing.PrivateKey(rawRepresentation: secret.key).publicKey
        #expect(try key.isValidSignature(.init(rawRepresentation: bytes(parts[2])), for: Data((parts[0] + "." + parts[1]).utf8)))
        #expect(try JSONDecoder().decode(T3Secret.self, from: JSONEncoder().encode(secret)) == secret)
    }

    nonisolated static let now = Date(timeIntervalSince1970: 1_800_000_000)
    nonisolated static func time(_ ago: TimeInterval) -> String { now.addingTimeInterval(-ago).formatted(.iso8601.year().month().day().time(includingFractionalSeconds: true)) }
    nonisolated static func thread(_ id: String, _ more: [String: Any]) -> [String: Any] {
        ["id": id, "projectId": "p", "title": "Rain on the map", "providerInstanceId": "codex_2", "status": "idle"].merging(more) { $1 }
    }
    nonisolated static func shell(_ threads: [[String: Any]]) -> T3Shell {
        var shell = T3Shell()
        _ = shell.take(["kind": "snapshot", "snapshot": ["projects": [["id": "p", "title": "Weather"]], "threads": threads]])
        return shell
    }

    /// Its turn is over, and what it sent out goes on: T3 has it at work until that is done, and so has the notch.
    @Test func atWorkInTheBackground() throws {
        func state(_ tasks: [[String: Any]], _ more: [String: Any] = [:]) -> T3Session? {
            let thread = Self.thread("t", ["status": "completed", "latestRunStartedAt": Self.time(900), "latestRunCompletedAt": Self.time(600), "lastVisitedAt": Self.time(300),
                                           "pendingBackgroundTasks": tasks].merging(more) { $1 })
            var shell = T3Shell()
            _ = shell.take(["kind": "snapshot", "snapshot": ["projects": [], "threads": [thread]]])
            return shell.sessions(now: Self.now).first
        }
        // An agent it sent out, a command it waits for; one of a kind not known here.
        for task: [String: Any] in [["kind": "subagent", "taskId": "a"], ["kind": "command", "taskId": "a", "awaited": true], ["kind": "background_task", "taskId": "a"], ["kind": "new", "taskId": "a"]] {
            let session = try #require(state([task]))
            #expect(session.state == .working && session.isInBackground && session.ended == nil && !session.wasOpen)
        }
        // A server it only started, a watch: its turn is over.
        #expect(state([["kind": "command", "taskId": "a"]]) == nil && state([["kind": "monitor", "taskId": "a"]]) == nil && state([]) == nil)
        #expect(state([["kind": "monitor", "taskId": "a"]], ["latestRunBackgroundWake": true])?.state == .working)
        #expect(state([["kind": "monitor", "taskId": "pull-request-watch:1"]], ["latestRunBackgroundWake": true]) == nil)
        #expect(state([["kind": "command", "taskId": "a", "needsUserAction": true]])?.state == .asks)
        // Stopped by its user.
        #expect(state([["kind": "subagent", "taskId": "a"]], ["status": "interrupted"]) == nil)
        // While its turn goes on it is simply at work; signing in again is no question.
        #expect(state([["kind": "subagent", "taskId": "a"]], ["status": "running"])?.isInBackground == false)
        #expect(state([], ["status": "running", "pendingRuntimeRequest": ["id": "q", "kind": "auth_refresh"]])?.state == .working)

        // One sent out waits itself: the thread the user talks in is what is shown.
        var shell = T3Shell()
        _ = shell.take(["kind": "snapshot", "snapshot": ["projects": [], "threads": [
            Self.thread("root", ["status": "completed", "latestRunCompletedAt": Self.time(600), "lastVisitedAt": Self.time(300)]),
            Self.thread("child", ["status": "completed", "latestRunCompletedAt": Self.time(60), "lineage": ["relationshipToParent": "subagent", "rootThreadId": "root"],
                                  "pendingBackgroundTasks": [["kind": "command", "taskId": "a", "awaited": true]]])]]])
        #expect(shell.sessions(now: Self.now).map(\.thread) == ["root"] && shell.sessions(now: Self.now).first?.isInBackground == true)
        // A long command says nothing until it is done: not dropped as one at work is that is not heard of.
        let quiet = Self.now.addingTimeInterval(-T3AppWatch.silence - 60)
        #expect(T3AppWatch.sessions(shell, heard: quiet, now: Self.now).count == 1)
        #expect(T3AppWatch.sessions(shell, heard: Self.now.addingTimeInterval(-T3AppWatch.longSilence - 60), now: Self.now).isEmpty)
        _ = shell.take(["kind": "thread.updated", "thread": Self.thread("root", ["status": "running"])])
        #expect(T3AppWatch.sessions(shell, heard: quiet, now: Self.now).isEmpty)
    }

    /// The model that works is the one named: the chat's own, one it sent out, or both (seen live on Dec 26: a chat of Gemini's waited for Claude Opus).
    @Test func whoIsAtWork() throws {
        func child(_ id: String, _ model: String, _ more: [String: Any] = [:]) -> [String: Any] {
            Self.thread(id, ["title": "Wind icons", "providerInstanceId": "claudeAgent_4", "modelSelection": ["model": model], "status": "running", "activityRunStartedAt": Self.time(120),
                             "lineage": ["relationshipToParent": "subagent", "parentThreadId": "root", "rootThreadId": "root"]].merging(more) { $1 })
        }
        func session(_ root: [String: Any], _ below: [[String: Any]] = []) throws -> T3Session {
            let own: [String: Any] = ["providerInstanceId": "antigravity", "modelSelection": ["model": "gemini-4-neon"], "status": "completed", "latestRunStartedAt": Self.time(900),
                                      "latestRunCompletedAt": Self.time(600), "lastVisitedAt": Self.time(300)]
            return try #require(Self.shell([Self.thread("root", own.merging(root) { $1 })] + below).sessions(now: Self.now).first)
        }
        func sent(_ id: String?) -> [String: Any] { ["kind": "subagent", "taskId": "a", "description": "Draw the wind"].merging(id.map { ["childThreadId": $0] } ?? [:]) { $1 } }
        let running: [String: Any] = ["status": "running", "activityRunStartedAt": Self.time(300)], opus = "claude-opus-5-6"

        // Its own turn is over, and the one it sent out waits for a long command: as it was seen.
        let waiting = child("a", opus, ["status": "completed", "activityRunStartedAt": NSNull(), "latestRunStartedAt": Self.time(120), "latestRunCompletedAt": Self.time(60),
                                        "pendingBackgroundTasks": [["kind": "command", "taskId": "c", "awaited": true]]])
        var one = try session(["pendingBackgroundTasks": [sent("a")], "runningSubagentCount": 1], [waiting])
        #expect(AgentMind.names(one) == "Claude Opus for Gemini" && one.state == .working && one.isLeftToThem && one.isInBackground)
        #expect(one.helpers.map(\.errand) == ["Wind icons"] && one.since == Self.now.addingTimeInterval(-120))
        // Both; only its own; its turn goes on, but it waits for the other.
        one = try session(running.merging(["runningSubagentCount": 1]) { $1 }, [child("a", opus)])
        #expect(AgentMind.names(one) == "Gemini and Claude Opus" && one.since == Self.now.addingTimeInterval(-300))
        #expect(try AgentMind.names(session(running)) == "Gemini")
        #expect(try AgentMind.names(session(running.merging(["blockedOnThreadWait": true]) { $1 }, [child("a", opus)])) == "Claude Opus for Gemini")
        #expect(try AgentMind.names(session(running.merging(["blockedOnThreadWait": true]) { $1 })) == "Gemini")
        // A command of its own beside it.
        #expect(try AgentMind.names(session(["pendingBackgroundTasks": [sent("a"), ["kind": "command", "taskId": "c", "awaited": true]]], [waiting])) == "Gemini and Claude Opus")
        // Several, alike and not; one of its own kind; one T3 names no thread for.
        #expect(try AgentMind.names(session(["pendingBackgroundTasks": [sent("a"), sent("b")]], [child("a", opus), child("b", opus)])) == "2 Claude Opus agents for Gemini")
        #expect(try AgentMind.names(session(running, [child("a", opus), child("b", "gpt-6")])) == "Gemini and 2 agents")
        #expect(try AgentMind.names(session(running, [child("a", "gemini-4-neon")])) == "Gemini and its agent")
        one = try session(["pendingBackgroundTasks": [sent(nil)], "runningSubagentCount": 1])
        #expect(AgentMind.names(one) == "An agent for Gemini" && one.helpers.map(\.errand) == ["Draw the wind"])
        #expect(try AgentMind.names(session(running.merging(["runningSubagentCount": 3]) { $1 })) == "Gemini and 3 agents")
        // One that waits for another it sent out itself: that one works.
        let below = child("b", "gpt-6", ["lineage": ["relationshipToParent": "subagent", "parentThreadId": "a", "rootThreadId": "root"]])
        let between = child("a", opus, ["status": "completed", "activityRunStartedAt": NSNull(), "latestRunCompletedAt": Self.time(60), "pendingBackgroundTasks": [sent("b")]])
        #expect(try AgentMind.names(session(["pendingBackgroundTasks": [sent("a")], "runningSubagentCount": 1], [between, below])) == "ChatGPT for Gemini")
        // The one that asks is the one that is named.
        one = try session(running, [child("a", opus, ["pendingRuntimeRequest": ["id": "q", "kind": "user_input"]]), child("b", "gpt-6")])
        #expect(one.state == .asks && AgentMind.names(one) == "Claude Opus for Gemini")
        // Done: only whose chat it is.
        one = try session(["latestRunCompletedAt": Self.time(10)])
        #expect(one.state == .done && one.helpers.isEmpty && !one.isLeftToThem && AgentMind.names(one) == "Gemini")
    }

    @Test func whatIsGoingOn() throws {
        var shell = Self.shell([
            Self.thread("run", ["status": "running", "activityRunStatus": "running", "activityRunStartedAt": Self.time(90), "latestVisibleMessage": ["role": "assistant", "text": "Looking at **the tiles**"]]),
            Self.thread("ask", ["status": "running", "activityRunStartedAt": Self.time(80), "pendingRuntimeRequest": ["id": "q", "kind": "user_input"]]),
            Self.thread("green", ["status": "completed", "latestRunCompletedAt": Self.time(10), "lastVisitedAt": Self.time(60)]),
            Self.thread("looked at", ["status": "completed", "latestRunCompletedAt": Self.time(60), "lastVisitedAt": Self.time(10)]),
            Self.thread("stopped", ["status": "interrupted", "latestRunCompletedAt": Self.time(10), "lastVisitedAt": Self.time(60)]),
            Self.thread("long ago", ["status": "completed", "latestRunCompletedAt": Self.time(90_000), "lastVisitedAt": Self.time(90_060)]),
            Self.thread("archived", ["status": "running", "archivedAt": Self.time(5)]),
            Self.thread("broken", ["status": "failed", "lastError": "The limit is reached", "latestRunCompletedAt": Self.time(9), "lastVisitedAt": Self.time(60)]),
            Self.thread("sent", ["status": "running", "lineage": ["relationshipToParent": "subagent", "rootThreadId": "looked at"]]),
        ])
        #expect(shell.isWhole)
        var sessions = shell.sessions(now: Self.now)
        func state(_ id: String) -> T3Session.State? { sessions.first { $0.thread == id }?.state }
        #expect(Set(sessions.map(\.thread)) == ["run", "ask", "green", "broken", "looked at"])
        #expect(state("run") == .working && state("ask") == .asks && state("green") == .done && state("broken") == .failed && state("looked at") == .working)
        let run = try #require(sessions.first { $0.thread == "run" })
        #expect(run.said == "Looking at the tiles" && run.project == "Weather" && run.title == "Rain on the map" && AgentBrand(provider: run.provider) == .codex)
        #expect(run.since.map { Self.now.timeIntervalSince($0).rounded() } == 90)
        // Opened in T3, on whichever machine.
        _ = shell.take(["kind": "thread.updated", "location": "active", "thread": Self.thread("green", ["status": "completed", "latestRunCompletedAt": Self.time(10), "lastVisitedAt": Self.time(1)])])
        _ = shell.take(["kind": "thread.removed", "threadId": "run"])
        sessions = shell.sessions(now: Self.now)
        #expect(state("green") == nil && state("run") == nil)
        let goesOn = shell.take(["kind": "snapshot-required"])
        #expect(!goesOn)
    }

    /// As T3 sends it: the whole list, and right after it one of the projects alone.
    @Test func whatIsAddedToTheProjectsLeavesTheThreads() {
        var shell = Self.shell([Self.thread("run", ["status": "running", "activityRunStartedAt": Self.time(90)])])
        let more: [String: Any] = ["projects": [["id": "p", "title": "Weather, renamed"]], "threads": [[String: Any]]()]
        _ = shell.take(["kind": "snapshot", "resolvedRepositoryIdentityRoots": ["/a"], "snapshot": more])
        #expect(shell.sessions(now: Self.now).map(\.project) == ["Weather, renamed"])
        _ = shell.take(["kind": "snapshot", "snapshot": more])
        #expect(shell.sessions(now: Self.now).isEmpty)
    }

    @Test func wordsAloneCanWait() {
        let one = T3Session(thread: "a", title: "t", project: "p", said: "x", provider: "codex", state: .working)
        var other = one
        other.said = "y"
        #expect(T3Connection.differOnlyInWords([one], [other]))
        other.state = .done
        #expect(!T3Connection.differOnlyInWords([one], [other]))
    }
}

/// How agents stand beside the notch, and when they go.
@Suite struct AgentStandingTests {
    private final class Stage {
        var time = Date(timeIntervalSince1970: 1_000_000), up: BannerKind?, front: pid_t = 0, posts: [BannerKind] = [], host = AgentHost(pid: 77, name: "Terminal", bundle: "com.apple.Terminal"), chat: ClaudeChats.Chat?
        lazy var center: AgentCenter = {
            // It ticks, as a real clock does: with one that stood still, two readings of it passed for the same moment, and no turn was
            // ever over in Claude's app (Dec 26).
            let center = AgentCenter { [self] in time += 0.001; return time }
            center.hooks.isFree = { [self] in up == nil }
            center.hooks.isUp = { [self] in up == $0 }
            center.hooks.isInFront = { [self] in front == $0.pid }
            center.hooks.host = { [self] _, _ in host }
            center.hooks.t3Host = { AgentHost(pid: 99, name: "T3 Code", bundle: AgentHost.t3Bundle) }
            center.hooks.post = { [self] kind, _ in up = kind; posts.append(kind) }
            center.hooks.dismiss = { [self] in if up == $0 { up = nil } }
            return center
        }()
    }

    private func event(_ name: String, _ more: [String: Any] = [:], session: String = "s1") -> AgentEvent {
        AgentEvent(try! JSONSerialization.data(withJSONObject: ["hook_event_name": name, "session_id": session, "cwd": "/a/weather-app"].merging(more) { $1 }))!
    }

    @Test func greenUntilItsAppIsComeTo() {
        let stage = Stage(), center = stage.center
        center.receive(event("UserPromptSubmit", ["prompt": "Show the rain on the map, please"]), process: getpid())
        #expect(center.marks == [AgentMark(brand: .claude, state: .working)] && center.sessions[0].title == "Show the rain on the map, please")
        center.receive(event("Stop", ["last_assistant_message": "The map shows the rain."]), process: getpid())
        #expect(center.marks.map(\.state) == [.done] && center.isShown && !center.isWorking && center.sessions[0].said == "The map shows the rain.")
        #expect(center.notice.map(AgentNoticeBanner.title) == "Show the rain on the map, please")
        center.cameToFront(5)
        #expect(center.isShown)
        center.cameToFront(77)
        #expect(!center.isShown)
    }

    /// One switched off on its tile is not heard; the others are, and Claude Code at work in T3 Code goes by T3's switch.
    @Test func oneAloneIsSwitchedOff() throws {
        let stage = Stage(), center = stage.center
        center.receive(event("UserPromptSubmit"), process: getpid())
        center.receive(AgentEvent(Data(#"{"session_id":"c1","hook_event_name":"UserPromptSubmit","prompt":"x","cwd":"/a/b"}"#.utf8), by: .codex)!, process: getpid())
        center.receive(event("PermissionRequest", ["tool_name": "Bash", "tool_input": ["command": "ls"]]), process: getpid())
        #expect(center.marks.map(\.brand) == [.claude, .codex] && center.isWaiting)
        center.settings.quiet = [.claude]
        center.hushQuiet()
        #expect(center.marks.map(\.brand) == [.codex] && !center.isWaiting && center.sessions.map(\.id) == ["c1"])
        center.receive(event("UserPromptSubmit", session: "s2"), process: getpid())
        #expect(center.sessions.map(\.id) == ["c1"])
        stage.host = AgentHost(pid: 99, name: "T3 Code", bundle: AgentHost.t3Bundle)
        center.receive(event("UserPromptSubmit", session: "s3"), process: getpid())
        #expect(center.marks.map(\.brand) == [.codex, .t3])
        (center.settings.quiet, center.settings.t3Quiet) = ([], true)
        center.hushQuiet()
        #expect(center.marks.map(\.brand) == [.codex] && !center.settings.wantsT3)
        // Kept over a restart; not there before, none is off.
        #expect(try JSONDecoder().decode(AgentSettings.self, from: JSONEncoder().encode(center.settings)) == center.settings)
        #expect(try JSONDecoder().decode(AgentSettings.self, from: Data(#"{"isOn":true,"takenOut":[]}"#.utf8)).quiet.isEmpty)
    }

    /// The app its user is in has no icon beside the notch, nor one in full screen there; elsewhere they are back (asked for, Dec 26).
    @Test func noIconOfTheAppItsUserIsIn() {
        let stage = Stage(), center = stage.center
        center.receive(event("UserPromptSubmit"), process: getpid())
        stage.host = AgentHost(pid: 88, name: "Codex", bundle: "com.openai.codex")
        center.receive(AgentEvent(Data(#"{"session_id":"c1","hook_event_name":"UserPromptSubmit","prompt":"x","cwd":"/a/b"}"#.utf8), by: .codex)!, process: getpid())
        #expect(center.marks.map(\.brand) == [.claude, .codex] && center.placesBeside == 2)
        stage.front = 77
        center.cameToFront(77)
        #expect(center.marks.map(\.brand) == [.codex] && center.sessions.count == 2 && center.placesBeside == 1)
        // In full screen on the notch's screen, though the keys go elsewhere.
        center.hooks.isFullscreen = { $0.bundle == "com.openai.codex" }
        center.cameToFront(77)
        #expect(center.marks.isEmpty && !center.isShown && center.placesBeside == 0 && center.isWorking)
        center.hooks.isFullscreen = { _ in false }
        stage.front = 5
        center.cameToFront(5)
        // Each in the place it had.
        #expect(center.marks.map(\.brand) == [.claude, .codex])
        // A question of it is told of all the same; its dot is not there.
        stage.front = 77
        center.cameToFront(77)
        center.receive(event("PermissionRequest", ["tool_name": "Bash", "tool_input": ["command": "ls"]]), process: getpid())
        #expect(center.isWaiting && stage.posts == [.agentRequest] && center.marks.map(\.brand) == [.codex])
        // Nor are made-up ones left out.
        center.demo(.several)
        #expect(center.isShown)
    }

    /// Looked at as it ends, no notice comes, and it is green for a glance to one who leaves its app at once.
    @Test func whatIsLookedAtIsNotLeftGreen() async throws {
        let stage = Stage(), center = stage.center
        center.hooks.glance = 0.05
        stage.front = 77
        center.receive(event("UserPromptSubmit"), process: getpid())
        center.receive(event("Stop"), process: getpid())
        #expect(center.marks.isEmpty && center.sessions.map(\.state) == [.done] && stage.posts.isEmpty)
        stage.front = 5
        center.cameToFront(5)
        #expect(center.marks.map(\.state) == [.done])
        for _ in 0..<200 where center.isShown { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!center.isShown && stage.posts.isEmpty)
    }

    /// An app's icon once, whatever number of its chats are about, with the dot of the one that needs its user most.
    @Test func oneIconForAllOfAnAppsChats() {
        let stage = Stage(), center = stage.center
        for session in ["s1", "s2", "s3"] { center.receive(event("UserPromptSubmit", session: session), process: getpid()) }
        #expect(center.marks == [AgentMark(brand: .claude, state: .working, count: 3)] && center.sessions.count == 3 && center.places == 1)
        center.receive(event("Stop", session: "s2"), process: getpid())
        #expect(center.marks == [AgentMark(brand: .claude, state: .done, count: 3)])
        center.receive(event("PermissionRequest", ["tool_name": "Bash", "tool_input": ["command": "ls"]], session: "s3"), process: getpid())
        #expect(center.marks == [AgentMark(brand: .claude, state: .asks, count: 3)])
        // They keep their places as their dots change.
        let a = AgentMark(brand: .claude, state: .working), b = AgentMark(brand: .t3, state: .working)
        #expect(AgentMark.gathered([(.t3, .asks), (.claude, .working)], after: [a, b]).map(\.brand) == [.claude, .t3])
        #expect(AgentMark.gathered([(.codex, .asks), (.t3, .done)], after: [a, b]).map(\.brand) == [.t3, .codex])
        // Too many: what needs its user is among those shown.
        let many = [a, b, AgentMark(brand: .codex, state: .working), AgentMark(brand: .antigravity, state: .working), AgentMark(brand: .cursor, state: .asks)]
        let (shown, rest) = AgentMark.fitted(many)
        #expect(shown.map(\.brand) == [.claude, .t3, .cursor] && rest == 2)
        #expect(AgentMark.fitted(many, most: 1).shown.map(\.brand) == [.cursor])
    }

    /// In auto mode nothing asks for a permission, and the question itself is all there is to go by.
    @Test func yellowWhileItWaitsForAnAnswer() {
        let stage = Stage(), center = stage.center
        let question: [String: Any] = ["tool_name": "AskUserQuestion", "tool_input": ["questions": [["question": "Which?"]]]]
        center.receive(event("UserPromptSubmit"), process: getpid())
        center.receive(event("PreToolUse", question), process: getpid())
        #expect(center.marks.map(\.state) == [.asks])
        // Something else it did at the same time has ended: that one still waits.
        center.receive(event("PostToolUse", ["tool_name": "Read", "tool_input": ["file_path": "/x"], "agent_id": "sub"]), process: getpid())
        #expect(center.marks.map(\.state) == [.asks])
        center.receive(event("PostToolUse", question), process: getpid())
        #expect(center.marks.map(\.state) == [.working])
        // A tool that needs nobody is no question.
        #expect(AgentEvent(try! JSONSerialization.data(withJSONObject: ["hook_event_name": "PreToolUse", "session_id": "s1", "cwd": "/a", "tool_name": "Bash", "tool_input": ["command": "ls"]])) == nil)
    }

    /// Told not to ask here, it is only yellow, and is answered where it runs.
    @Test func asksOnlyWhereItRunsIfToldTo() throws {
        var settings = AgentSettings()
        #expect(settings.asksHere)
        settings.asksHere = false
        #expect(try JSONDecoder().decode(AgentSettings.self, from: JSONEncoder().encode(settings)) == settings)
        #expect(try JSONDecoder().decode(AgentSettings.self, from: Data(#"{"isOn":true}"#.utf8)).asksHere)
        let stage = Stage(), center = stage.center
        center.settings = settings
        center.receive(event("UserPromptSubmit"), process: getpid())
        center.receive(event("PermissionRequest", ["tool_name": "Bash", "tool_input": ["command": "ls"]]), process: getpid())
        #expect(center.marks.map(\.state) == [.asks] && !center.isWaiting && stage.posts.isEmpty)
        // The rows went with the ones beside the notch before they had a switch of their own.
        #expect(try !JSONDecoder().decode(AgentSettings.self, from: Data(#"{"showsWorking":false}"#.utf8)).showsRows)
    }

    @Test(arguments: [("gemini-4-neon", "gemini", "Gemini"), ("anthropic/claude-opus-5", "claudeAgent", "Claude Opus"), ("claude-next", "claudeAgent", "Claude"), ("gpt-6-codex", "codex", "ChatGPT"), ("o4-mini", "codex", "ChatGPT"),
                      ("devstral-2", "opencode", "Mistral"), ("ollama/qwen3:30b", "opencode", "Qwen"), ("", "claudeAgent", "Claude"), ("default", "codex", "ChatGPT"), ("somethingnew-7", "opencode", "somethingnew-7")])
    func whoseModelItIs(_ model: String, _ provider: String, _ name: String) { #expect(AgentMind.name(model: model, provider: provider) == name) }

    /// In Claude's own app another chat may be the one on screen.
    @Test func inClaudesAppItIsTheChatThatCounts() async throws {
        let stage = Stage(), center = stage.center
        stage.host = AgentHost(pid: 77, name: "Claude", bundle: ClaudeChats.bundle)
        stage.front = 77
        let chat = ClaudeChats.Chat(file: URL(filePath: "/nowhere"), title: "Rain", opened: nil, isOnScreen: false)
        center.hooks.chat = { _ in chat }
        center.receive(event("UserPromptSubmit"), process: getpid())
        center.receive(event("Stop"), process: getpid())
        // Done at once; the notice once it is known which chat is on screen.
        #expect(center.sessions.map(\.state) == [.done] && center.marks.isEmpty)
        for _ in 0..<200 where stage.posts.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        #expect(center.sessions.map(\.state) == [.done] && center.sessions.first?.title == "Rain" && stage.posts == [.agentNotice])
        // Green beside the notch once its user is elsewhere, until that chat is opened.
        stage.front = 5
        center.cameToFront(5)
        #expect(center.marks.map(\.state) == [.done])
        center.seen("s1")
        #expect(!center.isShown)
    }

    /// In the open notch: who, where and what for, then since when.
    @Test func itsRowNamesWhoIsAtWork() throws {
        let stage = Stage(), center = stage.center, link = T3Link(id: "pc", name: "Studio-PC", origin: URL(string: "https://pc.example.com")!)
        var thread = T3Session(thread: "t", title: "Rain on the map", project: "Weather", provider: "antigravity", model: "gemini-4-neon", state: .working)
        (thread.helpers, thread.isLeftToThem) = ([.init(provider: "claudeAgent_4", model: "claude-opus-5-6", errand: "Wind icons")], true)
        center.take(link, [thread])
        #expect(center.sessions.map { $0.place() } == ["Claude Opus for Gemini in T3 Code · Studio-PC · Wind icons"])
        thread.isLeftToThem = false
        center.take(link, [thread])
        #expect(center.sessions.map { $0.place() } == ["Gemini and Claude Opus in T3 Code · Studio-PC · Weather"])
    }

    @Test func yellowWhileItAsks() throws {
        let stage = Stage(), center = stage.center
        center.receive(event("UserPromptSubmit"), process: getpid())
        center.receive(event("PermissionRequest", ["tool_name": "Bash", "tool_input": ["command": "ls"]]), process: getpid())
        #expect(center.marks.map(\.state) == [.asks])
        // Left to the terminal: it still waits.
        #expect(center.click(.leave, on: try #require(center.request)) && center.marks.map(\.state) == [.asks])
        center.receive(event("PostToolUse", ["tool_name": "Bash", "tool_input": ["command": "ls"]]), process: getpid())
        #expect(center.marks.map(\.state) == [.working])
    }

    @Test func severalStandInOrder() {
        let center = Stage().center
        center.demo(.several)
        // In the order they came: a dot that changes moves no icon.
        #expect(center.marks.map(\.brand) == [.claude, .codex, .antigravity] && center.marks.map(\.state) == [.working, .done, .asks] && center.places == 3)
        center.demo(.many)
        #expect(center.sessions.count == 5 && center.marks.map(\.brand) == [.claude, .codex, .antigravity, .t3] && center.places == AgentMark.most)
        #expect(AgentSettings().showsSeveral)
    }

    @Test func theIslandMakesRoomForThem() {
        let layout = IslandLayout(notch: CGSize(width: 185, height: 32), scale: .standard)
        func width(_ activity: CompactActivity) -> CGFloat { layout.size(for: .compact(activity)).width }
        #expect(width(.agents(1)) == width(.timer))
        #expect(width(.agents(1)) < width(.agents(2)) && width(.agents(2)) < width(.agents(4)))
        #expect(width(.agents(3)) == width(.agents(4)))
        #expect(layout.size(for: .compact(.agents(4))).height == 32)
    }

    @Test func theyStandBesideWhatPlays() throws {
        #expect(AgentSettings().besideMusic)
        #expect(try JSONDecoder().decode(AgentSettings.self, from: Data(#"{"isOn":true}"#.utf8)).besideMusic)
        #expect(try !JSONDecoder().decode(AgentSettings.self, from: Data(#"{"besideMusic":false}"#.utf8)).besideMusic)
        let center = Stage().center
        #expect(center.placesBeside == 0)
        center.demo(.several)
        #expect(center.placesBeside == 3)

        var i = IslandInputs()
        (i.nowPlayingActive, i.agentShown, i.agentPlaces) = (true, true, 2)
        #expect(IslandResolver.resolve(i) == .compact(.nowPlaying))
        i.agentWaiting = true
        #expect(IslandResolver.resolve(i) == .compact(.agents(2)))
        // A question does not send the music away when both have room.
        i.agentsStandBeside = true
        #expect(IslandResolver.resolve(i) == .compact(.nowPlaying))
        i.lyricsActive = true
        #expect(IslandResolver.resolve(i) == .compact(.lyrics))
        i.nowPlayingActive = false
        #expect(IslandResolver.resolve(i) == .compact(.agents(2)))

        var layout = IslandLayout(notch: CGSize(width: 185, height: 32), scale: .standard)
        var widths: [CGFloat] = []
        for count in [0, 1, 2, 4] {
            layout.agentsBeside = count
            widths.append(layout.size(for: .compact(.nowPlaying)).width)
            #expect(LockScreenLayout.size(layout, pill: .song, isOpen: false).width == widths[0])
        }
        #expect(widths == widths.sorted() && Set(widths).count == 4)
        #expect(layout.size(for: .compact(.lyrics)).width > widths[3])
        // As much on both sides, so that what plays stays where it was.
        let alone = layout.withoutAgents
        #expect(layout.size(for: .compact(.timer)).width == alone.size(for: .compact(.timer)).width + 2 * layout.agentWing(4))
        #expect(layout.size(for: .compact(.agents(4))) == alone.size(for: .compact(.agents(4))))
    }

    @Test func t3sThreadsComeAndGo() throws {
        let stage = Stage(), center = stage.center
        let link = T3Link(id: "pc", name: "Studio-PC", origin: URL(string: "https://pc.example.com")!)
        var thread = T3Session(thread: "t", title: "Rain on the map", project: "Weather", said: "Looking", provider: "claudeAgent", state: .working)
        center.take(link, [thread])
        #expect(center.marks.map(\.state) == [.working] && center.marks.map(\.brand) == [.t3] && center.sessions[0].place() == "Claude in T3 Code · Studio-PC · Weather" && center.sessions[0].place(withMachine: false) == "Claude in T3 Code · Weather" && center.sessions[0].host?.pid == 99)
        (thread.state, thread.question) = (.asks, .init(id: "q", isOpen: true))
        center.take(link, [thread])
        let request = try #require(center.request)
        #expect(request.kind == .elsewhere && request.title == "Has a question" && stage.posts == [.agentRequest] && center.marks.map(\.state) == [.asks])
        // Said again it is not asked again; closed here it does not come back, though it stays yellow.
        center.take(link, [thread])
        #expect(center.requests.count == 1)
        #expect(center.click(.leave, on: request))
        center.take(link, [thread])
        #expect(!center.isWaiting && center.marks.map(\.state) == [.asks])
        (thread.state, thread.question, thread.ended, thread.said) = (.done, nil, Date(timeIntervalSince1970: 999_999), "It rains")
        stage.up = nil
        center.take(link, [thread])
        #expect(center.marks.map(\.state) == [.done] && center.notice?.text == "It rains" && stage.posts == [.agentRequest, .agentNotice])
        // T3's app come to the front shows some thread, not this one for certain: T3 says when it was opened.
        center.cameToFront(99)
        #expect(center.isShown)
        center.take(link, [])
        #expect(!center.isShown)
        // Closed here: not back with the next word of it.
        center.take(link, [thread])
        center.seen(center.sessions[0].id)
        center.take(link, [thread])
        #expect(!center.isShown)
    }

    /// T3 marks a thread that is open as looked at in the moment it ends: it was never green. It is until T3 is come to.
    @Test func greenAlsoWhereTheThreadWasOpen() {
        let stage = Stage(), center = stage.center
        let link = T3Link(id: "pc", name: "Studio-PC", origin: URL(string: "https://pc.example.com")!)
        var thread = T3Session(thread: "t", title: "Rain on the map", project: "Weather", said: "Looking", provider: "codex", state: .working)
        center.take(link, [thread])
        (thread.state, thread.ended, thread.wasOpen) = (.done, Date(timeIntervalSince1970: 999_999), true)
        center.take(link, [thread])
        #expect(center.marks.map(\.state) == [.done] && stage.posts == [.agentNotice])
        center.cameToFront(99)
        #expect(!center.isShown)
        // One over before the app was started is no news.
        let other = Stage().center
        other.take(link, [thread])
        #expect(!other.isShown)
    }

    @Test func aServerNotHeardIsNotShown() {
        let center = Stage().center
        let link = T3Link(id: "pc", name: "PC", origin: URL(string: "https://pc.example.com")!)
        let thread = T3Session(thread: "t", title: "x", project: "p", provider: "codex", state: .asks, question: .init(id: "q", isOpen: false))
        center.take(link, [thread])
        #expect(center.request?.title == "Asks for a permission")
        center.take(link, nil)
        #expect(!center.isShown && !center.isWaiting)
        center.take(link, [thread])
        #expect(center.isWaiting)
    }
}

/// Against a T3 server started for it (`t3 serve --base-dir <folder>`): `NI_T3_DIR=<folder> swift test --filter T3LiveTests`.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["NI_T3_DIR"] != nil)) struct T3LiveTests {
    private actor Heard {
        var states: [T3Connection.State] = [], sessions: [T3Session]?, renewed: T3Secret?
        func take(_ news: T3Connection.News) {
            switch news {
            case .state(let state): states.append(state)
            case .sessions(let new): sessions = new
            case .renewed(let secret): renewed = secret
            }
        }
    }

    /// The switch, and nothing else: paired with and heard, and the same again after it was off.
    @MainActor @Test func theSwitchIsEnough() async throws {
        let suite = "t3-live-" + UUID().uuidString
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let model = AppModel(preferences: Preferences(defaults: try #require(UserDefaults(suiteName: suite)))), center = AgentCenter()
        // The hooks are not this test's, and go nowhere near the user's own files.
        let nowhere = FileManager.default.temporaryDirectory.appending(path: suite, directoryHint: .isDirectory)
        (model.preferences.agents.apps, model.preferences.agents.isOn) = (false, false)
        center.start(model)
        center.hooks.file = { ClaudeSettingsFile(maker: $0, folder: nowhere.appending(path: $0.rawValue, directoryHint: .isDirectory)) }
        func isHeard() async throws -> Bool {
            for _ in 0..<200 { if center.t3.hearsThisMac { return true }; try await Task.sleep(for: .milliseconds(100)) }
            return false
        }
        center.turn(true)
        #expect(try await isHeard())
        let link = try #require(model.preferences.agents.t3.first)
        #expect(link.isLocal && model.preferences.agents.t3.count == 1 && center.t3.problem == nil)
        center.turn(false)
        try await Task.sleep(for: .milliseconds(200))
        #expect(!center.t3.hearsThisMac && model.preferences.agents.t3 == [link])
        center.turn(true)
        #expect(try await isHeard())
        #expect(model.preferences.agents.t3 == [link])
        center.stop()
        T3Keychain.remove(link.id)
    }

    @Test func pairedHeardAndRenewed() async throws {
        let invite = try #require(await T3Local.invite())
        let (link, secret) = try await T3Connection.pair(invite, isLocal: true)
        #expect(!link.id.isEmpty && !link.name.isEmpty && secret.expires.timeIntervalSinceNow > 1800)
        // Once only.
        await #expect(throws: T3Connection.Failure.refused) { try await T3Connection.pair(invite, isLocal: true) }
        // As if it ran out in a minute: asked anew by itself.
        var old = secret
        old.expires = Date().addingTimeInterval(60)
        let heard = Heard()
        let task = Task { await T3Connection(link: link, secret: old) { await heard.take($0) }.run() }
        for _ in 0..<100 { if await heard.sessions != nil { break }; try await Task.sleep(for: .milliseconds(100)) }
        #expect(await heard.states == [.on])
        #expect(await heard.sessions != nil)
        let renewed = try #require(await heard.renewed)
        #expect(renewed.token != secret.token && renewed.key == secret.key && renewed.expires > old.expires)
        // Quiet for longer than a request may take: still there.
        try await Task.sleep(for: .seconds(28))
        #expect(await heard.states == [.on])
        task.cancel()
        var wrong = secret
        wrong.token = "x" + secret.token
        let other = Heard()
        await T3Connection(link: link, secret: wrong) { await other.take($0) }.run()
        #expect(await other.states == [.refused])
    }
}
