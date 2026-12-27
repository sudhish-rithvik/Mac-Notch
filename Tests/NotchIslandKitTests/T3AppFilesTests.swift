import AppKit
import Foundation
import Testing
@testable import NotchIslandKit

/// T3's files as its app writes them, made up here.
private struct MadeUp {
    let folder = FileManager.default.temporaryDirectory.appending(path: "t3app\(UInt32.random(in: 0...9_999_999))")
    var files: URL { folder.appending(path: "t3code_app_0.indexeddb.leveldb") }
    static let database = 2, lists = 2, about = 4

    init() throws { try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true) }

    static func varint(_ value: Int) -> [UInt8] { value < 128 ? [UInt8(value)] : [UInt8(value & 127 | 128)] + varint(value >> 7) }
    static func little(_ value: Int, _ count: Int) -> [UInt8] { (0..<count).map { UInt8(value >> (8 * $0) & 255) } }
    static func text16(_ text: String) -> [UInt8] { text.utf16.flatMap { [UInt8($0 >> 8), UInt8($0 & 255)] } }
    static func named(_ text: String) -> [UInt8] { varint(text.utf16.count) + text16(text) }

    typealias Change = (key: [UInt8], value: [UInt8]?)

    static let names: [Change] = [
        ([0, 0, 0, 0, 201] + named("t3code_app_0@1") + named("t3code:connection-runtime"), [2]),
        ([0, 0, 0, 0, 201] + named("t3code_app_0@1") + named("t3code:cloud-auth"), [4]),
        ([0, 2, 0, 0, 50, 2, 0], text16("shell")), ([0, 2, 0, 0, 50, 4, 0], text16("server-config")), ([0, 2, 0, 0, 50, 3, 0], text16("thread")),
    ]
    static func key(_ store: Int, _ machine: String, index: Int = 1) -> [UInt8] { [0, 2, UInt8(store), UInt8(index), 1] + named(machine) }

    /// A long one is packed by the browser; here in one piece or, to try them, with a repeated letter told of by where it was.
    static func packed(_ plain: [UInt8]) -> [UInt8] {
        [0xff, 0x11, 0x02] + varint(plain.count) + [0xf8] + little(plain.count - 1, 3) + plain
    }

    static func written(_ json: [String: Any], packed isPacked: Bool = true) -> [UInt8] {
        let text = String(decoding: try! JSONSerialization.data(withJSONObject: json), as: UTF8.self)
        let letters = text.utf16.flatMap { [UInt8($0 & 255), UInt8($0 >> 8)] }
        let plain = [0xff, 0x15, 0xfe] + [UInt8](repeating: 0, count: 12) + [0xff, 0x10, 0, UInt8(ascii: "c")] + varint(letters.count) + letters
        return isPacked ? packed(plain) : plain
    }

    static func list(_ machine: String, _ threads: [[String: Any]], form: Int = 4) -> [UInt8] {
        written(["schemaVersion": form, "environmentId": machine, "snapshot": ["snapshotSequence": 7, "projects": [["id": "p", "title": "Weather"]], "threads": threads]])
    }
    static func put(_ machine: String, _ threads: [[String: Any]], form: Int = 4) -> Change { (key(lists, machine), [1] + list(machine, threads, form: form)) }
    static func name(_ machine: String, _ name: String) -> Change {
        (key(about, machine), [1] + written(["environmentId": machine, "config": ["environment": ["label": name]]], packed: false))
    }

    static func batch(_ changes: [Change], from sequence: Int) -> [UInt8] {
        var bytes = little(sequence, 8) + little(changes.count, 4)
        for (key, value) in changes {
            bytes.append(value == nil ? 0 : 1)
            bytes += varint(key.count) + key
            if let value { bytes += varint(value.count) + value }
        }
        return bytes
    }

    /// The records after what is in the file already.
    func add(_ changes: [Change], from sequence: Int, to file: String = "000003.log") throws {
        let url = files.appending(path: file)
        var bytes = (try? Data(contentsOf: url)).map { [UInt8]($0) } ?? []
        var rest = Self.batch(changes, from: sequence)[...], isFirst = true
        repeat {
            let left = LevelLog.block - bytes.count % LevelLog.block
            if left < 7 { bytes += [UInt8](repeating: 0, count: left); continue }
            let piece = rest.prefix(left - 7), isLast = piece.count == rest.count
            bytes += [0, 0, 0, 0] + Self.little(piece.count, 2) + [isFirst ? isLast ? 1 : 2 : isLast ? 4 : 3] + piece
            (rest, isFirst) = (rest.dropFirst(piece.count), false)
        } while !rest.isEmpty
        let handle = try FileHandle(forWritingTo: { if !FileManager.default.fileExists(atPath: url.path) { try Data().write(to: url) }; return url }())
        let old = try handle.seekToEnd()
        try handle.write(contentsOf: Data(bytes[Int(old)...]))
        try handle.close()
    }

    /// A table with a block for every two entries.
    func table(_ changes: [Change], from sequence: Int, _ file: String) throws {
        var entries: [([UInt8], [UInt8])] = []
        for (at, change) in changes.enumerated() {
            let about = (sequence + at) << 8 | (change.value == nil ? 0 : 1)
            entries.append((change.key + Self.little(about, 8), change.value ?? []))
        }
        entries.sort { $0.0.lexicographicallyPrecedes($1.0) }
        func block(_ entries: [([UInt8], [UInt8])]) -> [UInt8] {
            var before: [UInt8] = [], bytes: [UInt8] = []
            for (name, value) in entries {
                let same = zip(name, before).prefix { $0 == $1 }.count
                bytes += Self.varint(same) + Self.varint(name.count - same) + Self.varint(value.count) + name[same...] + value
                before = name
            }
            return bytes + Self.little(0, 4) + Self.little(1, 4)
        }
        var bytes: [UInt8] = [], index: [([UInt8], [UInt8])] = []
        func write(_ block: [UInt8]) -> [UInt8] {
            defer { bytes += block + [0, 0, 0, 0, 0] }
            return Self.varint(bytes.count) + Self.varint(block.count)
        }
        for at in stride(from: 0, to: entries.count, by: 2) {
            let some = Array(entries[at..<min(at + 2, entries.count)])
            index.append((some.last!.0, write(block(some))))
        }
        let nothing = write(block([])), places = nothing + write(block(index))
        bytes += places + [UInt8](repeating: 0, count: 40 - places.count) + [0x57, 0xfb, 0x80, 0x8b, 0x24, 0x75, 0x47, 0xdb]
        try Data(bytes).write(to: files.appending(path: file))
    }
}

@Suite struct T3AppFilesTests {
    private func thread(_ id: String, _ more: [String: Any] = [:]) -> [String: Any] { T3Tests.thread(id, more) }
    private func threads(_ news: T3AppFiles.News?, _ machine: String) -> [String]? {
        (news?.lists[machine]?["threads"] as? [[String: Any]])?.compactMap { $0["id"] as? String }
    }

    @Test func theLogIsReadAndGoneOnWith() throws {
        let made = try MadeUp()
        var files = T3AppFiles(folder: made.folder)
        #expect(files.look() == nil && files.written == nil)
        // Longer than a block, so in pieces.
        let long = String(repeating: "Időjárás ", count: 9000)
        try made.add(MadeUp.names, from: 1)
        try made.add([MadeUp.put("pc", [thread("a", ["title": long])]), MadeUp.name("pc", "Studio-PC"), MadeUp.put("mac", [thread("m")])], from: 10)
        var news = files.look()
        #expect(news?.isWhole == true && threads(news, "pc") == ["a"] && threads(news, "mac") == ["m"] && news?.names == ["pc": "Studio-PC"])
        let title = (news?.lists["pc"]?["threads"] as? [[String: Any]])?.first?["title"] as? String
        #expect(title == long && files.written?.lastPathComponent == "000003.log")
        // Only what is new.
        news = files.look()
        #expect(news?.isWhole == false && news?.lists.isEmpty == true && news?.gone.isEmpty == true)
        for round in 0..<12 {
            try made.add([MadeUp.put("pc", [thread("b\(round)", ["title": long])])], from: 20 + round)
            news = files.look()
            #expect(news?.isWhole == false && threads(news, "pc") == ["b\(round)"] && news?.lists.count == 1)
        }
        // Taken out in T3, and a form not known: nothing is known of it any more.
        try made.add([(MadeUp.key(MadeUp.lists, "pc"), nil), MadeUp.put("mac", [thread("m")], form: 5)], from: 40)
        news = files.look()
        #expect(news?.lists.isEmpty == true && news?.gone == ["pc", "mac"])
    }

    @Test func aRecordHalfWrittenWaits() throws {
        let made = try MadeUp(), log = made.files.appending(path: "000003.log")
        try made.add(MadeUp.names + [MadeUp.put("pc", [thread("a")])], from: 1)
        let before = try Data(contentsOf: log)
        try made.add([MadeUp.put("pc", [thread("b", ["title": String(repeating: "x", count: 40_000)])])], from: 10)
        let whole = try Data(contentsOf: log)
        for cut in [before.count + 3, before.count + 900, 32768 + 4, 40_000, whole.count - 1] {
            try whole.prefix(cut).write(to: log)
            var files = T3AppFiles(folder: made.folder)
            #expect(threads(files.look(), "pc") == ["a"])
            #expect(files.look()?.lists.isEmpty == true)
            try whole.write(to: log)
            #expect(threads(files.look(), "pc") == ["b"])
        }
    }

    @Test func theTablesAreReadAndTheLastWordCounts() throws {
        let made = try MadeUp()
        try made.table(MadeUp.names + [MadeUp.put("pc", [thread("old")]), MadeUp.put("away", [thread("x")]), MadeUp.name("pc", "Studio-PC"), ([0, 2, 3, 1, 1, 0], [1])], from: 1, "000001.ldb")
        try made.table([MadeUp.put("pc", [thread("newer")]), (MadeUp.key(MadeUp.lists, "away"), nil)], from: 50, "000002.ldb")
        try made.add([(MadeUp.key(9, "else"), [1, 2, 3])], from: 60)
        var files = T3AppFiles(folder: made.folder)
        let news = files.look()
        #expect(threads(news, "pc") == ["newer"] && news?.names == ["pc": "Studio-PC"] && news?.gone == ["away"])
        // A new file to write to: everything again.
        try made.add([MadeUp.put("pc", [thread("newest")])], from: 70, to: "000004.log")
        let next = files.look()
        #expect(next?.isWhole == true && threads(next, "pc") == ["newest"] && files.written?.lastPathComponent == "000004.log")
        files.skipped = ["pc"]
        files.startOver()
        #expect(files.look()?.lists["pc"] == nil)
    }

    /// Longer than 64 KB when packed, it is in a file of its own.
    @Test func aLongListIsInItsOwnFile() throws {
        let made = try MadeUp(), number = 0x9f2f7
        let blob = made.folder.appending(path: "t3code_app_0.indexeddb.blob/2/f2/9f2f7")
        try FileManager.default.createDirectory(at: blob.deletingLastPathComponent(), withIntermediateDirectories: true)
        let list = MadeUp.list("pc", [thread("a")])
        try Data(list).write(to: blob)
        let place: [UInt8] = [0] + MadeUp.varint(number) + MadeUp.named("application/x") + MadeUp.varint(list.count)
        try made.add(MadeUp.names + [(MadeUp.key(MadeUp.lists, "pc"), [1, 0xff, 0x11, 0x01] + MadeUp.varint(list.count) + [0]), (MadeUp.key(MadeUp.lists, "pc", index: 3), place)], from: 1)
        var files = T3AppFiles(folder: made.folder)
        #expect(threads(files.look(), "pc") == ["a"])
        try FileManager.default.removeItem(at: blob)
        files.startOver()
        #expect(files.look()?.gone == ["pc"])
    }

    @Test func whatIsPackedComesOut() {
        #expect(Snappy.unpacked([11, 0x0c, 97, 98, 99, 100, 0x0d, 4]) == Array("abcdabcdabc".utf8))
        #expect(Snappy.unpacked([5, 0, 97, 0x0e, 1, 0]) == Array("aaaaa".utf8))
        for broken: [UInt8] in [[], [4, 0, 97], [4, 0, 97, 0x0e, 9, 0], [4, 0, 97, 0x0e], [200], [2, 0xf8, 1]] { #expect(Snappy.unpacked(broken[...]) == nil) }
    }

    /// Whatever is in the files, nothing breaks.
    @Test func rubbishIsNothing() throws {
        let made = try MadeUp(), log = made.files.appending(path: "000003.log"), table = made.files.appending(path: "000001.ldb")
        try made.table(MadeUp.names + [MadeUp.put("pc", [thread("a")])], from: 1, "000001.ldb")
        try made.add(MadeUp.names + [MadeUp.put("pc", [thread("a")]), MadeUp.name("pc", "PC")], from: 20)
        let good = (try Data(contentsOf: log), try Data(contentsOf: table))
        for _ in 0..<300 {
            var bad = good
            for _ in 0..<Int.random(in: 1...6) {
                bad.0[Int.random(in: 0..<bad.0.count)] = .random(in: 0...255)
                bad.1[Int.random(in: 0..<bad.1.count)] = .random(in: 0...255)
            }
            try bad.0.prefix(Int.random(in: 0...bad.0.count)).write(to: log)
            try bad.1.write(to: table)
            var files = T3AppFiles(folder: made.folder)
            _ = files.look()
            _ = files.look()
        }
    }

    private nonisolated final class Told: @unchecked Sendable {
        private let lock = NSLock()
        private var all: [[T3AppWatch.List]] = []
        func add(_ lists: [T3AppWatch.List]) { lock.withLock { all.append(lists) } }
        var last: [T3AppWatch.List]? { lock.withLock { all.last } }
        func waits(_ isIt: ([T3AppWatch.List]) -> Bool) async throws -> Bool {
            for _ in 0..<250 { if let last, isIt(last) { return true }; try await Task.sleep(for: .milliseconds(20)) }
            return false
        }
    }

    @Test func aWriteIsHeard() async throws {
        func time(_ ago: TimeInterval) -> String { Date().addingTimeInterval(-ago).formatted(.iso8601.year().month().day().time(includingFractionalSeconds: true)) }
        let made = try MadeUp(), told = Told()
        // Yesterday's: at work then, which says nothing of now.
        try made.add(MadeUp.names + [MadeUp.name("pc", "Studio-PC"), MadeUp.put("pc", [thread("a", ["status": "running", "updatedAt": time(80_000)])])], from: 1)
        let watch = T3AppWatch(folder: made.folder, skipped: ["mac"])
        watch.start { told.add($0) }
        defer { watch.stop() }
        #expect(try await told.waits { $0.map(\.name) == ["Studio-PC"] && $0[0].sessions.isEmpty })
        try made.add([MadeUp.put("mac", [thread("m", ["status": "running"])]), MadeUp.put("pc", [thread("a", ["status": "running", "updatedAt": time(80_000)])])], from: 20)
        #expect(try await told.waits { $0.count == 1 && $0[0].sessions.map(\.state) == [.working] && $0[0].sessions[0].project == "Weather" })
        // T3 goes on in a new file, and there again.
        try made.add([MadeUp.put("pc", [thread("a", ["status": "running", "pendingRuntimeRequest": ["id": "q", "kind": "user_input"]])])], from: 30, to: "000005.log")
        #expect(try await told.waits { $0.first?.sessions.map(\.state) == [.asks] })
        try made.add([MadeUp.put("pc", [thread("a", ["status": "completed", "latestRunCompletedAt": time(1), "lastVisitedAt": time(60)])])], from: 40, to: "000005.log")
        #expect(try await told.waits { $0.first?.sessions.map(\.state) == [.done] })
        try made.add([(MadeUp.key(MadeUp.lists, "pc"), nil)], from: 50, to: "000005.log")
        #expect(try await told.waits { $0.isEmpty })
    }

    @Test func oneSilentForLongIsNotAtWork() {
        let shell = T3Tests.shell([thread("run", ["status": "running"]), thread("ask", ["status": "running", "pendingRuntimeRequest": ["id": "q", "kind": "user_input"]])])
        func states(_ silent: TimeInterval) -> Set<String> { Set(T3AppWatch.sessions(shell, heard: T3Tests.now.addingTimeInterval(-silent), now: T3Tests.now).map(\.thread)) }
        #expect(states(60) == ["run", "ask"] && states(T3AppWatch.silence + 1) == ["ask"])
    }

    @Test func onlyWithThisMacsOwn() throws {
        var settings = AgentSettings()
        #expect(settings.wantsT3 && settings.t3Heard.isEmpty)
        let mac = T3Link(id: "mac", name: "Mac", origin: URL(string: "http://127.0.0.1:1")!, isLocal: true)
        settings.t3 = [mac]
        #expect(settings.t3Heard == [mac])
        // Switched off, or taken back in T3, it is not heard, nor what comes with it; off, the key is kept for the next time.
        settings.isOn = false
        #expect(settings.t3Heard.isEmpty && !settings.wantsT3 && settings.t3 == [mac])
        (settings.isOn, settings.t3TakenOut) = (true, true)
        #expect(settings.t3Heard.isEmpty && !settings.wantsT3)
        #expect(try JSONDecoder().decode(AgentSettings.self, from: JSONEncoder().encode(settings)) == settings)
        // One pasted from another machine, as could once be done: that one comes through this Mac's T3 now.
        settings.t3.insert(T3Link(id: "pc", name: "PC", origin: URL(string: "https://pc.example.com")!), at: 0)
        #expect(try JSONDecoder().decode(AgentSettings.self, from: JSONEncoder().encode(settings)).t3 == [mac])
    }

    /// T3's own files on this Mac, only read: `NI_T3_APP=1`. Says how many, never what.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["NI_T3_APP"] != nil)) func theRealOnes() throws {
        var files = T3AppFiles()
        let clock = ContinuousClock()
        var news: T3AppFiles.News?
        let took = clock.measure { news = files.look() }
        let found = try #require(news)
        for (machine, list) in found.lists {
            var shell = T3Shell()
            _ = shell.take(["kind": "snapshot", "snapshot": list])
            print("t3 app:", machine.prefix(8), "named:", found.names[machine] != nil, "threads:", (list["threads"] as? [Any])?.count ?? -1, "shown:", shell.sessions().count)
        }
        print("t3 app: read in", took, "goes on in", files.written?.lastPathComponent ?? "-")
        #expect(!found.lists.isEmpty && found.gone.isEmpty)
    }
}
