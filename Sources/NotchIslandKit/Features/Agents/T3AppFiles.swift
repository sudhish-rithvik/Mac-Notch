import Foundation

/// What T3 Code's app keeps on this Mac of the machines it is connected to: each one's list of threads, as its server sent it
/// (`T3Shell`). It is the app's IndexedDB, which is LevelDB's files; they are only read, and only the two stores named here. T3's
/// keys, its accounts and what is written in the threads are elsewhere and not looked at.
nonisolated struct T3AppFiles {
    /// What has been written since the last look.
    struct News {
        /// Every machine there is stands in it; else only those with something new.
        var isWhole: Bool
        /// By the machine's ID.
        var lists: [String: [String: Any]] = [:]
        /// Whose list was taken out, or is of a form not known here.
        var gone: Set<String> = []
        var names: [String: String] = [:]
    }

    static let database = "t3code:connection-runtime", form = 4
    static var folder: URL { URL.applicationSupportDirectory.appending(path: "t3code-v2/IndexedDB", directoryHint: .isDirectory) }

    /// The machines not to be read: heard straight from their servers.
    var skipped: Set<String> = []

    let files: URL, blobs: URL
    private var stores: (database: Int, lists: Int, about: Int)?
    /// The file T3 writes to now, and how far it has been read.
    private var log: Int?, read = 0

    init(folder: URL = T3AppFiles.folder) {
        files = folder.appending(path: "t3code_app_0.indexeddb.leveldb", directoryHint: .isDirectory)
        blobs = folder.appending(path: "t3code_app_0.indexeddb.blob", directoryHint: .isDirectory)
    }

    /// Everything is read anew the next time.
    mutating func startOver() { (stores, log, read) = (nil, nil, 0) }

    /// The file T3 writes to now.
    var written: URL? { log.map { files.appending(path: Self.name($0, "log")) } }

    private static func name(_ number: Int, _ kind: String) -> String { String(format: "%06d.", number) + kind }

    /// nil: nothing is there, or nothing known.
    mutating func look() -> News? {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: files.path)) ?? []
        func numbers(_ kind: String) -> [Int] { names.filter { $0.hasSuffix("." + kind) }.compactMap { Int($0.dropLast(kind.count + 1)) }.sorted() }
        let logs = numbers("log")
        guard let newest = logs.last else { startOver(); return nil }
        // T3 goes on in the same file; else in a new one, and what the old one held is in the tables now.
        if newest == log, let stores {
            var found = Newest()
            readLog(newest, keeping: { Self.isWanted($0, stores) }, into: &found)
            return news(found, stores, isWhole: false)
        }
        startOver()
        let tables = numbers("ldb").compactMap { LevelTable(files.appending(path: Self.name($0, "ldb"))) }
        var about = Newest()
        for table in tables { table.entries(from: .init(0, 0, 0), to: .init(0, 0, 0)) { about.take($0) } }
        for log in logs { readLog(log, keeping: { $0.store == 0 && $0.index == 0 }, into: &about) }
        guard let database = Self.database(in: about) else { return nil }
        for table in tables { table.entries(from: .init(database, 0, 0), to: .init(database, 0, 0)) { about.take($0) } }
        guard let lists = Self.store("shell", of: database, in: about), let server = Self.store("server-config", of: database, in: about) else { return nil }
        let stores = (database, lists, server)
        var found = Newest()
        for store in [lists, server] {
            for table in tables { table.entries(from: .init(database, store, 1), to: .init(database, store, 3)) { if $0.key.index != 2 { found.take($0) } } }
        }
        for log in logs { readLog(log, keeping: { Self.isWanted($0, stores) }, into: &found) }
        (self.stores, log) = (stores, newest)
        return news(found, stores, isWhole: true)
    }

    private static func isWanted(_ key: IndexedKey, _ stores: (database: Int, lists: Int, about: Int)) -> Bool {
        key.database == stores.database && (key.store == stores.lists || key.store == stores.about) && (key.index == 1 || key.index == 3)
    }

    /// The last word on each key: a later file may hold an earlier one.
    private struct Newest {
        var entries: [IndexedKey: (sequence: UInt64, value: [UInt8]?)] = [:]
        mutating func take(_ entry: LevelEntry) {
            if let known = entries[entry.key], known.sequence >= entry.sequence { return }
            entries[entry.key] = (entry.sequence, entry.value)
        }
    }

    private mutating func readLog(_ number: Int, keeping isWanted: (IndexedKey) -> Bool, into found: inout Newest) {
        let from = number == log ? read : 0
        read = from
        guard let file = try? FileHandle(forReadingFrom: files.appending(path: Self.name(number, "log"))) else { return }
        defer { try? file.close() }
        // (From the beginning of its block: that is what the records are laid out by.)
        let start = from / LevelLog.block * LevelLog.block
        guard (try? file.seek(toOffset: UInt64(start))) != nil, let data = try? file.readToEnd() else { return }
        read = start + LevelLog.entries([UInt8](data), from: from - start, keeping: isWanted) { found.take($0) }
    }

    // MARK: IndexedDB

    private static func database(in found: Newest) -> Int? {
        for (key, entry) in found.entries where (key.database, key.store, key.index) == (0, 0, 0) && key.rest.first == 201 {
            guard let value = entry.value, value.count <= 8 else { continue }
            var name = ByteReader(key.rest.dropFirst())
            guard name.text16() != nil, name.text16() == database else { continue }
            return value.reversed().reduce(0) { $0 << 8 | Int($1) }
        }
        return nil
    }

    private static func store(_ name: String, of database: Int, in found: Newest) -> Int? {
        for (key, entry) in found.entries where (key.database, key.store, key.index) == (database, 0, 0) && key.rest.first == 50 {
            var rest = ByteReader(key.rest.dropFirst())
            guard let id = rest.varint(), rest.byte() == 0, let value = entry.value, ByteReader.text16(value[...]) == name else { continue }
            return id
        }
        return nil
    }

    private func news(_ found: Newest, _ stores: (database: Int, lists: Int, about: Int), isWhole: Bool) -> News {
        var news = News(isWhole: isWhole)
        for (key, entry) in found.entries where key.index == 1 {
            var rest = ByteReader(key.rest[...])
            guard rest.byte() == 1, let machine = rest.text16(), !skipped.contains(machine) else { continue }
            var root: [String: Any]?
            if let value = entry.value { root = json(value, blob: found.entries[IndexedKey(key.database, key.store, 3, key.rest)]?.value) }
            if root?["environmentId"] as? String != machine { root = nil }
            if key.store == stores.lists {
                if root?["schemaVersion"] as? Int == Self.form, let list = root?["snapshot"] as? [String: Any], list["threads"] is [[String: Any]] { news.lists[machine] = list } else { news.gone.insert(machine) }
            } else if let about = (root?["config"] as? [String: Any])?["environment"] as? [String: Any], let name = (about["label"] as? String)?.nonEmpty {
                news.names[machine] = AgentText.visible(name)
            }
        }
        return news
    }

    /// A value is a version, then what the browser wrote: as it is, packed, or in a file of its own when it is long.
    private func json(_ value: [UInt8], blob: [UInt8]?) -> [String: Any]? {
        var reader = ByteReader(value[...])
        guard reader.varint() != nil else { return nil }
        var written = Array(reader.rest)
        if written.starts(with: [0xff, 0x11, 0x01]) {
            guard let blob, let file = file(blob), let data = try? Data(contentsOf: file) else { return nil }
            written = [UInt8](data)
        }
        if written.starts(with: [0xff, 0x11, 0x02]) {
            guard let plain = Snappy.unpacked(written[3...]) else { return nil }
            written = plain
        }
        guard let text = Self.text(written) else { return nil }
        return (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]
    }

    private func file(_ blob: [UInt8]) -> URL? {
        var reader = ByteReader(blob[...])
        guard reader.byte() != nil, let number = reader.varint(), let database = stores?.database else { return nil }
        return blobs.appending(path: String(format: "%x/%02x/%x", database, number >> 8 & 0xff, number))
    }

    /// A text as the browser writes one: its version (and where a trailer is), V8's version, then the letters.
    private static func text(_ written: [UInt8]) -> String? {
        var reader = ByteReader(written[...])
        guard reader.byte() == 0xff, reader.varint() != nil else { return nil }
        if reader.rest.first == 0xfe { guard reader.take(13) != nil else { return nil } }
        guard reader.byte() == 0xff, reader.varint() != nil else { return nil }
        while reader.rest.first == 0 { _ = reader.byte() }
        guard let kind = reader.byte(), let count = reader.varint(), let letters = reader.take(count) else { return nil }
        switch kind {
        case UInt8(ascii: "\""): return String(String.UnicodeScalarView(letters.map { Unicode.Scalar($0) }))
        case UInt8(ascii: "S"): return String(decoding: letters, as: UTF8.self)
        case UInt8(ascii: "c"):
            let first = letters.startIndex
            return String(decoding: (0..<count / 2).map { UInt16(letters[first + 2 * $0]) | UInt16(letters[first + 2 * $0 + 1]) << 8 }, as: UTF16.self)
        default: return nil
        }
    }
}

// MARK: - LevelDB

/// IndexedDB's own key: whose it is, and the rest.
nonisolated struct IndexedKey: Hashable {
    var database, store, index: Int
    var rest: [UInt8]

    init(_ database: Int, _ store: Int, _ index: Int, _ rest: [UInt8] = []) { (self.database, self.store, self.index, self.rest) = (database, store, index, rest) }

    init?(_ bytes: ArraySlice<UInt8>) {
        var reader = ByteReader(bytes)
        guard let sizes = reader.byte(), let database = reader.number(Int(sizes >> 5) + 1), let store = reader.number(Int(sizes >> 2 & 7) + 1), let index = reader.number(Int(sizes & 3) + 1) else { return nil }
        self.init(database, store, index, Array(reader.rest))
    }

    /// The order the files are in, as far as it matters here.
    func isBefore(_ other: IndexedKey) -> Bool { (database, store, index) < (other.database, other.store, other.index) }
}

nonisolated struct LevelEntry {
    var key: IndexedKey
    var sequence: UInt64
    /// nil: taken out.
    var value: [UInt8]?
}

/// The file that is written to: records in blocks, each a batch of changes.
nonisolated enum LevelLog {
    static let block = 32768

    /// `bytes`: the file from the beginning of a block. Returns where the next look goes on: a record not all there yet is left for it.
    static func entries(_ bytes: [UInt8], from: Int, keeping isWanted: (IndexedKey) -> Bool, take: (LevelEntry) -> Void) -> Int {
        var at = from, done = from, record: [UInt8] = []
        while true {
            let left = block - at % block
            if left < 7 {
                guard at + left <= bytes.count else { return done }
                at += left
                if record.isEmpty { done = at }
                continue
            }
            guard at + 7 <= bytes.count else { return done }
            let count = Int(bytes[at + 4]) | Int(bytes[at + 5]) << 8, kind = bytes[at + 6], end = at + 7 + count
            // (Nothing: the rest of the block was never written.)
            if kind == 0 || count + 7 > left {
                guard at + left <= bytes.count else { return done }
                (at, record) = (at + left, [])
                done = at
                continue
            }
            guard end <= bytes.count else { return done }
            if kind < 3 { record = [] }
            record += bytes[at + 7..<end]
            at = end
            if kind == 1 || kind == 4 {
                batch(record, keeping: isWanted, take: take)
                record = []
                done = at
            }
        }
    }

    private static func batch(_ record: [UInt8], keeping isWanted: (IndexedKey) -> Bool, take: (LevelEntry) -> Void) {
        var reader = ByteReader(record[...])
        guard var sequence = reader.fixed(8), let count = reader.fixed(4) else { return }
        for _ in 0..<count {
            guard let kind = reader.byte(), kind < 2, let size = reader.varint(), let name = reader.take(size) else { return }
            var value: ArraySlice<UInt8>?
            if kind == 1 {
                guard let size = reader.varint(), let bytes = reader.take(size) else { return }
                value = bytes
            }
            if let key = IndexedKey(name), isWanted(key) { take(LevelEntry(key: key, sequence: sequence, value: value.map { Array($0) })) }
            sequence += 1
        }
    }
}

/// A file that is done: its keys in order, in blocks, with a list of the blocks at the end. Only the blocks asked for are read.
nonisolated struct LevelTable {
    private let file: FileHandle
    private let blocks: [(last: IndexedKey, at: Int, size: Int)]

    init?(_ url: URL) {
        guard let file = try? FileHandle(forReadingFrom: url), let end = try? file.seekToEnd(), end >= 48, let footer = Self.read(file, Int(end) - 48, 48),
              footer.suffix(8) == [0x57, 0xfb, 0x80, 0x8b, 0x24, 0x75, 0x47, 0xdb] else { return nil }
        var reader = ByteReader(footer[...])
        guard reader.varint() != nil, reader.varint() != nil, let at = reader.varint(), let size = reader.varint(), let list = Self.block(file, at, size) else { return nil }
        var blocks: [(IndexedKey, Int, Int)] = []
        for (name, value) in list {
            var place = ByteReader(value[...])
            guard let key = IndexedKey(name.dropLast(8)), let at = place.varint(), let size = place.varint() else { return nil }
            blocks.append((key, at, size))
        }
        (self.file, self.blocks) = (file, blocks)
    }

    func entries(from first: IndexedKey, to last: IndexedKey, take: (LevelEntry) -> Void) {
        for block in blocks where !block.last.isBefore(first) {
            for (name, value) in Self.block(file, block.at, block.size) ?? [] where name.count > 8 {
                var tail = ByteReader(name.suffix(8))
                guard let key = IndexedKey(name.dropLast(8)), !key.isBefore(first), !last.isBefore(key), let about = tail.fixed(8) else { continue }
                take(LevelEntry(key: key, sequence: about >> 8, value: about & 0xff == 1 ? value : nil))
            }
            if last.isBefore(block.last) { return }
        }
    }

    private static func read(_ file: FileHandle, _ at: Int, _ count: Int) -> [UInt8]? {
        guard at >= 0, count >= 0, count <= 64 << 20, (try? file.seek(toOffset: UInt64(at))) != nil, let data = try? file.read(upToCount: count), data.count == count else { return nil }
        return [UInt8](data)
    }

    private static func block(_ file: FileHandle, _ at: Int, _ size: Int) -> [(name: [UInt8], value: [UInt8])]? {
        guard size < 64 << 20, var bytes = read(file, at, size + 1), let kind = bytes.popLast(), kind < 2 else { return nil }
        if kind == 1 {
            guard let plain = Snappy.unpacked(bytes[...]) else { return nil }
            bytes = plain
        }
        guard bytes.count >= 4 else { return nil }
        var tail = ByteReader(bytes.suffix(4))
        guard let restarts = tail.fixed(4), restarts < bytes.count / 4 else { return nil }
        var reader = ByteReader(bytes[..<(bytes.count - 4 - 4 * Int(restarts))]), name: [UInt8] = [], entries: [([UInt8], [UInt8])] = []
        while !reader.rest.isEmpty {
            // (A name goes on from the one before it.)
            guard let same = reader.varint(), let more = reader.varint(), let count = reader.varint(), same <= name.count, let new = reader.take(more), let value = reader.take(count) else { return nil }
            name = Array(name[..<same] + new)
            entries.append((name, Array(value)))
        }
        return entries
    }
}

nonisolated enum Snappy {
    static func unpacked(_ packed: ArraySlice<UInt8>) -> [UInt8]? {
        var reader = ByteReader(packed)
        guard let size = reader.varint(), size <= 64 << 20 else { return nil }
        var plain: [UInt8] = []
        plain.reserveCapacity(size)
        while let tag = reader.byte() {
            var count = Int(tag >> 2) + 1, back: Int
            switch tag & 3 {
            case 0:
                if count > 60 {
                    guard let long = reader.number(count - 60) else { return nil }
                    count = long + 1
                }
                guard let letters = reader.take(count) else { return nil }
                plain += letters
                continue
            case 1:
                guard let low = reader.byte() else { return nil }
                (count, back) = (Int(tag >> 2 & 7) + 4, Int(tag >> 5) << 8 | Int(low))
            default:
                guard let far = reader.number(tag & 3 == 2 ? 2 : 4) else { return nil }
                back = far
            }
            guard back > 0, back <= plain.count, plain.count + count <= size else { return nil }
            for _ in 0..<count { plain.append(plain[plain.count - back]) }
        }
        return plain.count == size ? plain : nil
    }
}

/// Bytes one after the other; nil as soon as there are not as many as it takes.
nonisolated struct ByteReader {
    private(set) var rest: ArraySlice<UInt8>

    init(_ bytes: ArraySlice<UInt8>) { rest = bytes }

    mutating func byte() -> UInt8? { rest.popFirst() }

    mutating func take(_ count: Int) -> ArraySlice<UInt8>? {
        guard count >= 0, count <= rest.count else { return nil }
        defer { rest = rest.dropFirst(count) }
        return rest.prefix(count)
    }

    mutating func varint() -> Int? {
        var value = 0, shift = 0
        while let byte = rest.popFirst() {
            guard shift < 56 else { return nil }
            value |= Int(byte & 0x7f) << shift
            if byte < 0x80 { return value }
            shift += 7
        }
        return nil
    }

    mutating func fixed(_ count: Int) -> UInt64? { take(count).map { $0.reversed().reduce(0) { $0 << 8 | UInt64($1) } } }

    /// Up to seven bytes of it: what is longer is no number met here.
    mutating func number(_ count: Int) -> Int? {
        guard let value = fixed(count), value < 1 << 56 else { return nil }
        return Int(value)
    }

    /// IndexedDB's own: how many letters, then two bytes for each, the greater first.
    mutating func text16() -> String? {
        guard let count = varint(), count < 1 << 24, let letters = take(2 * count) else { return nil }
        return Self.text16(letters)
    }

    static func text16(_ letters: ArraySlice<UInt8>) -> String {
        let first = letters.startIndex
        return String(decoding: (0..<letters.count / 2).map { UInt16(letters[first + 2 * $0]) << 8 | UInt16(letters[first + 2 * $0 + 1]) }, as: UTF16.self)
    }
}
