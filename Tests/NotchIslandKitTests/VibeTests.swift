import AppKit
import SwiftUI
import Testing
@testable import NotchIslandKit

/// Mistral's Vibe: its hooks, what they say, and what only the chat's folder says. (The payloads and the folder are as Vibe 3.2.8 writes them.)
@Suite struct VibeTests {
    private static func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "vibe-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func event(_ name: String, _ more: [String: Any] = [:], session: String = "v1", folder: String = "/x/unified/v1", parent: String? = nil) -> AgentEvent? {
        let base: [String: Any] = ["hook_event_name": name, "session_id": session, "transcript_path": folder, "cwd": "/Users/tester/weather-app", "parent_session_id": parent ?? NSNull()]
        return AgentEvent(try! JSONSerialization.data(withJSONObject: base.merging(more) { $1 }), by: .vibe)
    }

    /// The small file Vibe lists a chat by.
    private static func write(_ status: String, title: String? = nil, changed: Date, root: String = "v1", id: String = "v1", in folder: URL) throws {
        let session: [String: Any] = ["id": id, "rootSessionId": root, "title": title ?? NSNull(), "status": ["type": status], "updatedAt": Int(changed.timeIntervalSince1970 * 1000)]
        try JSONSerialization.data(withJSONObject: ["summary_version": 1, "entry": ["session_id": id, "session": session]]).write(to: folder.appending(path: "listing-summary.json"), options: .atomic)
    }

    @Test func whatItSaysOfItself() throws {
        let began = try #require(event("pre_agent", ["prompt": "Show the rain on the map", "input_kind": "user"]))
        #expect(began.kind == .began && began.maker == .vibe && began.asker == "Vibe" && began.project == "weather-app" && began.asked == "Show the rain on the map" && began.agent == nil)
        #expect(event("post_tool", ["tool_name": "file_system.bash", "tool_status": "success"])?.kind == .used(signature: "file_system.bash"))
        let done = try #require(event("post_agent", ["response_text": "The map shows the rain."]))
        #expect(done.kind == .done("The map shows the rain.", goesOn: false) && done.said == "The map shows the rain.")
        func notification(_ kind: String, _ message: String = "") -> AgentEvent.Kind? { event("notification", ["notification_type": kind, "message": message])?.kind }
        #expect(notification("approval_requested") == .needsUser && notification("question_asked") == .needsUser && notification("turn_completed") == nil)
        #expect(notification("turn_failed", "Vibe's turn failed: Rate limit exceeded\nMore") == .failed("Rate limit exceeded") && notification("turn_failed") == .failed("Stopped by an error"))
        #expect(event("session_end", ["reason": "exit"])?.kind == .closed && event("session_start") == nil && event("pre_llm") == nil && event("pre_agent", session: "") == nil)
        // A chat without a folder of its own runs in the user's.
        #expect(event("pre_agent", ["cwd": NSHomeDirectory()])?.project == "Vibe")
        #expect(AgentText.project("/Users/tester/.vibe/worktrees/weather-app-1a2b3c4d/rain") == "weather-app")
    }

    /// One it sent out is no session of its own; one split off from another is.
    @Test func whoseItIs() throws {
        let root = try Self.folder(), records = AgentRecords()
        defer { try? FileManager.default.removeItem(at: root) }
        for (id, main) in [("sent", "v1"), ("fork", "fork")] {
            try FileManager.default.createDirectory(at: root.appending(path: id), withIntermediateDirectories: true)
            try Self.write("running", title: "Rain on the map", changed: .now, root: main, id: id, in: root.appending(path: id))
        }
        func filled(_ name: String, _ session: String, _ more: [String: Any] = ["tool_name": "x"]) throws -> AgentEvent {
            var event = try #require(event(name, more, session: session, folder: root.appending(path: session).path, parent: "v0"))
            records.fill(&event)
            return event
        }
        let sent = try filled("post_tool", "sent"), fork = try filled("post_tool", "fork")
        #expect(sent.session == "v1" && sent.agent == "sent" && fork.session == "fork" && fork.agent == nil && fork.title == "Rain on the map")
        // Its end, or its error, is not that of the one the user talks to.
        #expect(try filled("session_end", "sent").kind == .used(signature: "") && filled("session_end", "fork").kind == .closed)
        // Not written down yet: of the one it names.
        #expect(try filled("post_tool", "unknown").session == "v0")
    }

    @Test func itsHooksComeAndGo() throws {
        let folder = try Self.folder(), helper = folder.appending(path: ClaudeHooks.helperName), file = ClaudeSettingsFile(maker: .vibe, folder: folder)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data("#!/bin/sh\n".utf8).write(to: helper)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helper.path)
        #expect(file.isFound && file.url.lastPathComponent == "hooks.toml")
        try file.install(helper: helper)
        #expect(try file.commands().count == VibeHooks.events.count && file.finding(isOn: true, helper: helper) == .asItShouldBe)
        #expect(try file.finding(isOn: true, helper: URL(filePath: "/Applications/Elsewhere.app/\(ClaudeHooks.helperName)")) == .moved)
        let once = try String(contentsOf: file.url, encoding: .utf8)
        try file.install(helper: helper)
        #expect(try String(contentsOf: file.url, encoding: .utf8) == once)
        try file.remove()
        #expect(!FileManager.default.fileExists(atPath: file.url.path))
        // As they were headed while the page had other names.
        for place in ["Live Activities > Coding Agents", "Coding Agents"] {
            let older = once.replacing("Settings > AI Live Activities", with: "Settings > \(place)")
            #expect(older != once)
            try Data(older.utf8).write(to: file.url)
            try file.install(helper: helper)
            #expect(try String(contentsOf: file.url, encoding: .utf8) == once)
            try file.remove()
            #expect(!FileManager.default.fileExists(atPath: file.url.path))
        }
        // Someone else's stay, letter for letter, whether something was put after ours or not.
        for theirs in ["[[hooks]]\nname = \"lint\"\ntype = \"post_tool\"\ncommand = \"uv run lint \\\"$PWD\\\"\"\n", "# mine\n\n[[hooks]]\nname = 'x'\ntype = 'session_end'\ncommand = 'x.sh'"] {
            try Data(theirs.utf8).write(to: file.url)
            try file.install(helper: helper)
            #expect(try file.commands().count == VibeHooks.events.count && String(contentsOf: file.url, encoding: .utf8).hasPrefix(theirs))
            let more = "\n[[hooks]]\nname = \"later\"\ntype = \"pre_tool\"\ncommand = \"y.sh\"\n"
            let text = try String(contentsOf: file.url, encoding: .utf8) + more
            let without = try VibeHooks.removing(from: text)
            #expect(without.hasPrefix(theirs) && without.contains(more.dropFirst()) && !without.contains("NotchIsland"))
            try file.remove()
            #expect(try String(contentsOf: file.url, encoding: .utf8) == theirs)
        }
        // Written as one list, no table can come after it: such a file is left alone.
        for theirs in ["hooks = [{ name = \"a\", type = \"pre_tool\", command = \"x\" }]\n", "[hooks]\na = 1\n"] {
            try Data(theirs.utf8).write(to: file.url)
            #expect(throws: ClaudeSettingsFile.Failure.unreadable) { try file.install(helper: helper) }
            #expect(try String(contentsOf: file.url, encoding: .utf8) == theirs)
        }
    }

    /// Vibe shows its user whatever a hook writes: the command ends well and without a word, also with the app gone.
    @Test func withoutTheAppItIsSilent() throws {
        let process = Process(), output = Pipe()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = ["-c", VibeHooks.command(helper: "/nowhere/it's gone/\(ClaudeHooks.helperName)")]
        (process.standardOutput, process.standardError, process.standardInput) = (output, output, FileHandle.nullDevice)
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0 && output.fileHandleForReading.readDataToEndOfFile().isEmpty)
    }

    private nonisolated final class Signs: @unchecked Sendable {
        private let lock = NSLock()
        private var all: [VibeWatch.Sign] = []
        func add(_ sign: VibeWatch.Sign) { lock.withLock { all.append(sign) } }
        func has(_ sign: VibeWatch.Sign, within seconds: Double) async throws -> Bool {
            for _ in 0..<Int(seconds * 50) {
                if lock.withLock({ all.contains { "\($0)" == "\(sign)" } }) { return true }
                try await Task.sleep(for: .milliseconds(20))
            }
            return false
        }
    }

    /// Stopped by its user, which no hook says. An "idle" from before the turn is none of it.
    @Test func aStoppedTurnIsSeen() async throws {
        let folder = try Self.folder(), signs = Signs(), began = Date()
        defer { try? FileManager.default.removeItem(at: folder) }
        try Self.write("idle", changed: began.addingTimeInterval(-5), in: folder)
        let watch = VibeWatch(folder: folder.path, began: began) { _, sign in signs.add(sign) }
        defer { watch.stop() }
        try await Task.sleep(for: .milliseconds(200))
        try Self.write("idle", changed: began.addingTimeInterval(-4), in: folder)
        #expect(try await !signs.has(.stopped, within: 2.4))
        try Self.write("running", changed: began.addingTimeInterval(1), in: folder)
        try await Task.sleep(for: .milliseconds(900))
        try Self.write("idle", changed: began.addingTimeInterval(4), in: folder)
        #expect(try await signs.has(.stopped, within: 6))
    }

    /// Answered in Vibe: at work again before the tool is through.
    @Test func anAnswerIsSeen() async throws {
        let folder = try Self.folder(), signs = Signs(), journal = folder.appending(path: "journal")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: journal, withIntermediateDirectories: true)
        for name in ["0000000000000001.jsonl", "0000000000000021.jsonl"] { try Data("{}\n".utf8).write(to: journal.appending(path: name)) }
        let watch = VibeWatch(folder: folder.path) { _, sign in signs.add(sign) }
        defer { watch.stop() }
        watch.asked(in: folder.path)
        #expect(try await !signs.has(.goesOn, within: 1.2))
        let file = try FileHandle(forWritingTo: journal.appending(path: "0000000000000021.jsonl"))
        try file.seekToEnd()
        try file.write(contentsOf: Data("{}\n".utf8))
        try file.close()
        #expect(try await signs.has(.goesOn, within: 5))
    }

    /// From its first word to its end, by its own icon.
    @MainActor @Test func itStandsAtTheNotch() throws {
        let center = AgentCenter()
        center.hooks.host = { _, _ in AgentHost(pid: 77, name: "Vibe", bundle: "ai.mistral.lechat.desktop") }
        center.hooks.isInFront = { _ in false }
        func tell(_ name: String, _ more: [String: Any] = [:]) throws { center.receive(try #require(event(name, more)), process: getpid()) }
        try tell("pre_agent", ["prompt": "Show the rain on the map"])
        #expect(center.marks == [AgentMark(brand: .vibe, state: .working)] && center.sessions[0].title == "Show the rain on the map" && center.sessions[0].asker == "Vibe")
        try tell("notification", ["notification_type": "approval_requested"])
        #expect(center.marks.map(\.state) == [.asks])
        try tell("post_tool", ["tool_name": "file_system.bash"])
        #expect(center.marks.map(\.state) == [.working])
        try tell("post_agent", ["response_text": "The map shows the rain."])
        #expect(center.marks.map(\.state) == [.done] && center.sessions[0].said == "The map shows the rain.")
        // Vibe lets go of a chat nothing goes on in: it is still green.
        try tell("session_end")
        #expect(center.marks.map(\.state) == [.done])
        center.seen("v1")
        try tell("pre_agent")
        try tell("session_end")
        #expect(center.marks.isEmpty)
    }

    /// Left and right of the notch alike, the dot is on the notch's side of its icon.
    @MainActor @Test func theDotIsOnTheNotchsSide() throws {
        let marks = [AgentMark(brand: .claude, state: .asks), AgentMark(brand: .vibe, state: .asks)], height: CGFloat = 32, dot = IslandLayout.agentDot
        for isLeading in [true, false] {
            let renderer = ImageRenderer(content: AgentMarks(isLeading: isLeading, shown: marks, rest: 0, height: height, glyphSide: 24).environment(\.colorScheme, .dark))
            renderer.scale = 4
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            if let folder = ProcessInfo.processInfo.environment["NI_INSPECT"] {
                try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
                try bitmap.representation(using: .png, properties: [:])?.write(to: URL(filePath: folder).appending(path: "dot-\(isLeading ? "left" : "right").png"))
            }
            func isDot(_ x: CGFloat) throws -> Bool {
                let color = try #require(bitmap.colorAt(x: Int(x * 4), y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB)), wanted = try #require(NSColor(AgentStyle.color(.asks)).usingColorSpace(.sRGB))
                return color.alphaComponent > 0.9 && abs(color.redComponent - wanted.redComponent) < 0.1 && abs(color.greenComponent - wanted.greenComponent) < 0.1 && abs(color.blueComponent - wanted.blueComponent) < 0.15
            }
            let width = CGFloat(bitmap.pixelsWide) / 4
            #expect(try isDot(isLeading ? width - dot / 2 : dot / 2) && !isDot(isLeading ? dot / 2 : width - dot / 2), "\(isLeading)")
        }
    }
}
