import CryptoKit
import Foundation

/// Whether Codex runs the app's hooks: it runs only those its user trusted, and keeps a fingerprint of each in its `config.toml`,
/// `[hooks.state."<hooks.json>:stop:1:0"]`. The same hooks put in again have the same one, so they are trusted still. Only read, never written:
/// trusting is the user's click. (Codex's own way of taking the fingerprint, checked on Dec 26, 2026 against nine of its; should it change, the
/// app knows as before, once Codex is heard.)
nonisolated enum CodexTrust {
    /// Every one of the app's hooks is trusted as it stands, and none is switched off there.
    static func covers(hooks text: String, at paths: Set<String>, config: String) -> Bool {
        guard let root = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any], let events = root["hooks"] as? [String: Any] else { return false }
        let known = trusted(in: config)
        var count = 0
        for (event, groups) in events {
            for (at, group) in (groups as? [[String: Any]] ?? []).enumerated() {
                for (index, hook) in (group["hooks"] as? [[String: Any]] ?? []).enumerated() {
                    guard let command = hook["command"] as? String, command.contains(ClaudeHooks.helperName) else { continue }
                    let name = label(event)
                    guard let print = fingerprint(event: name, matcher: group["matcher"] as? String, command: command, timeout: hook["timeout"] as? Int),
                          paths.contains(where: { known["\($0):\(name):\(at):\(index)"] == print }) else { return false }
                    count += 1
                }
            }
        }
        return count > 0
    }

    /// "PermissionRequest" is "permission_request" there.
    private static func label(_ event: String) -> String {
        event.reduce(into: "") { $0 += $1.isUppercase ? ($0.isEmpty ? "" : "_") + $1.lowercased() : String($1) }
    }

    static func fingerprint(event: String, matcher: String?, command: String, timeout: Int?) -> String? {
        // (What Codex gives one that does not say.)
        let seconds = timeout ?? (event == "interrupt" ? 1 : 600)
        var hook: [String: Any] = ["event_name": event, "hooks": [["type": "command", "command": command, "timeout": seconds, "async": false] as [String: Any]]]
        hook["matcher"] = matcher
        guard let data = try? JSONSerialization.data(withJSONObject: hook, options: [.sortedKeys, .withoutEscapingSlashes]) else { return nil }
        return "sha256:" + SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// The fingerprints by their hook's place. Of the file, which holds more than that, nothing else is looked at.
    private static func trusted(in config: String) -> [String: String] {
        var found: [String: String] = [:], place: String?
        for line in config.split(whereSeparator: \.isNewline) {
            let line = line.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") {
                place = line.hasPrefix("[hooks.state.\"") && line.hasSuffix("\"]") ? String(line.dropFirst(14).dropLast(2)).replacing("\\\"", with: "\"").replacing("\\\\", with: "\\") : nil
            } else if let at = place, let equals = line.firstIndex(of: "=") {
                let name = line[..<equals].trimmingCharacters(in: .whitespaces), value = line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces)
                if name == "trusted_hash" { found[at] = value.trimmingCharacters(in: CharacterSet(charactersIn: "\"'")) }
                if name == "enabled", value.hasPrefix("false") {
                    found[at] = nil
                    place = nil
                }
            }
        }
        return found
    }
}

nonisolated extension ClaudeSettingsFile {
    /// Codex runs the app's hooks as they stand in this file.
    var isTrustedByCodex: Bool {
        guard maker == .codex, let hooks = try? String(contentsOf: url, encoding: .utf8),
              let config = try? String(contentsOf: folder.appending(path: "config.toml"), encoding: .utf8) else { return false }
        return CodexTrust.covers(hooks: hooks, at: [url.path, url.resolvingSymlinksInPath().path], config: config)
    }
}
