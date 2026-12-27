import Foundation
import Testing
@testable import NotchIslandKit

/// Links any web page can open: the ones for testing are the developer's alone.
struct DeveloperLinkTests {
    @Test(arguments: ["demo/media", "demo/reset", "demo/hover?inside=1", "demo/freeze", "demo/agent?state=working"])
    func theOnesForTestingAreTheDevelopers(_ link: String) throws {
        #expect(try #require(AppCommand.parse(URL(string: "notchisland://\(link)")!)).isDeveloperOnly)
    }

    @Test(arguments: ["open", "close", "pin", "anchor/front", "anchor/release", "record", "media/toggle", "timer?minutes=5", "timer/cancel",
                      "stopwatch", "whatsnew", "whatsnew/details", "display?on=auto"])
    func theRestAreEveryones(_ link: String) throws {
        #expect(try !#require(AppCommand.parse(URL(string: "notchisland://\(link)")!)).isDeveloperOnly)
    }
}

/// The agents' files looked at as the app starts.
struct AgentHooksAtStartTests {
    private func file(_ text: String?) throws -> (ClaudeSettingsFile, URL) {
        let root = FileManager.default.temporaryDirectory.appending(path: "ni-hooks-\(UUID().uuidString)", directoryHint: .isDirectory)
        let folder = root.appending(path: "dot", directoryHint: .isDirectory), helper = root.appending(path: ClaudeHooks.helperName)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("#!/bin/sh\n".utf8).write(to: helper)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helper.path)
        let file = ClaudeSettingsFile(folder: folder)
        if let text { try Data(text.utf8).write(to: file.url) }
        return (file, helper)
    }

    @Test func leftInWithTheSwitchOffTheyAreFoundAndComeOut() throws {
        let before = "{\n  \"model\": \"opus\"\n}\n"
        let (file, helper) = try file(before)
        try file.install(helper: helper)
        #expect(try file.finding(isOn: true, helper: helper) == .asItShouldBe)
        #expect(try file.finding(isOn: true, helper: URL(filePath: "/Applications/Else.app/\(ClaudeHooks.helperName)")) == .moved)
        #expect(try file.finding(isOn: false, helper: helper) == .leftBehind)
        try file.remove()
        #expect(try String(contentsOf: file.url, encoding: .utf8) == before)
        #expect(try file.finding(isOn: false, helper: helper) == .asItShouldBe)
        #expect(try file.finding(isOn: true, helper: helper) == .takenOut)
    }

    @Test(arguments: [nil, "{}\n", "{ \"hooks\": { \"Stop\": [ { \"hooks\": [ { \"type\": \"command\", \"command\": \"say done\" } ] } ] } }"])
    func withNoneOfOursNothingIsTouched(_ text: String?) throws {
        let (file, helper) = try file(text)
        #expect(try file.finding(isOn: false, helper: helper) == .asItShouldBe)
        #expect((try? String(contentsOf: file.url, encoding: .utf8)) == text)
        #expect(!FileManager.default.fileExists(atPath: file.backup.path))
    }

    @Test func aFileThatCannotBeReadIsLeftAlone() throws {
        let (file, helper) = try file("{ not JSON")
        #expect(throws: ClaudeSettingsFile.Failure.unreadable) { try file.finding(isOn: false, helper: helper) }
    }
}
