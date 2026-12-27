import AppKit
import Foundation
import PDFKit
import Testing
@testable import NotchIslandKit

@MainActor @Suite struct ShelfMoreTests {
    func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ShelfMoreTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func png(_ side: Int, in folder: URL, name: String = "picture") throws -> URL {
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                                samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let url = folder.appendingPathComponent("\(name).png")
        try #require(rep.representation(using: .png, properties: [:])).write(to: url)
        return url
    }

    @Test func thePillShowsOnlyWhenNothingElseDoes() {
        var inputs = IslandInputs(shelfCountActive: true)
        #expect(IslandResolver.resolve(inputs) == .compact(.shelf))
        inputs.nowPlayingActive = true
        #expect(IslandResolver.resolve(inputs) == .compact(.nowPlaying))
        inputs.nowPlayingActive = false
        inputs.isHidden = true
        #expect(IslandResolver.resolve(inputs) == .idle)
    }

    @Test func droppedTextLinksAndPicturesBecomeFilesTheShelfDeletesWithThem() async throws {
        let defaults = try #require(UserDefaults(suiteName: "ShelfMoreTests.\(UUID().uuidString)"))
        let shelf = ShelfStore(defaults: defaults)
        #expect(await shelf.add(.text("Meeting notes for Monday")).value == 1)
        #expect(await shelf.add(.link(URL(string: "https://example.com/page")!)).value == 1)
        let made = shelf.items.map(\.url)
        #expect(made[0].pathExtension == "txt")
        #expect(try String(contentsOf: made[0], encoding: .utf8) == "Meeting notes for Monday")
        #expect(made[1].lastPathComponent == "example.com.webloc")
        shelf.clear()
        #expect(made.allSatisfy { !FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) })
    }

    /// Dragged out (Clear ▸ After Dragging Out): the entry goes, the file the shelf made stays for
    /// what it was dropped on, which may read it later. Removed by hand, it goes with the entry.
    @Test func aMadeFileDraggedOutOutlivesItsEntry() async throws {
        let defaults = try #require(UserDefaults(suiteName: "ShelfMoreTests.\(UUID().uuidString)"))
        let shelf = ShelfStore(defaults: defaults)
        #expect(await shelf.add(.text("Dragged out \(UUID().uuidString)")).value == 1)
        #expect(await shelf.add(.text("Removed by hand \(UUID().uuidString)")).value == 1)
        let made = shelf.items.map(\.url)
        try #require(made.count == 2)
        defer { made.forEach { try? FileManager.default.removeItem(at: $0) } }
        // Two days on the shelf before: its last day begins with the drag.
        let old = Date.now.addingTimeInterval(-172_800)
        try FileManager.default.setAttributes([.creationDate: old, .modificationDate: old], ofItemAtPath: made[0].path(percentEncoded: false))
        shelf.preview = shelf.items[0].id
        shelf.forget([shelf.items[0].id])
        #expect(shelf.items.map(\.url) == [made[1]] && shelf.preview == nil)
        #expect(ShelfStore(defaults: defaults).items.count == 1, "kept so")
        #expect(FileManager.default.fileExists(atPath: made[0].path(percentEncoded: false)))
        let changed = try #require(FileManager.default.attributesOfItem(atPath: made[0].path(percentEncoded: false))[.modificationDate] as? Date)
        #expect(Date.now.timeIntervalSince(changed) < 60)
        shelf.remove(shelf.items[0].id)
        #expect(!FileManager.default.fileExists(atPath: made[1].path(percentEncoded: false)))
    }

    @Test func madeFilesNoEntryPointsAtGoAfterADay() throws {
        let folder = try folder(), other = try self.folder()
        defer { [folder, other].forEach { try? FileManager.default.removeItem(at: $0) } }
        let now = Date.now
        func file(_ name: String, hours: Double, in folder: URL) throws -> URL {
            let url = folder.appendingPathComponent(name)
            try name.write(to: url, atomically: true, encoding: .utf8)
            let date = now.addingTimeInterval(-hours * 3600)
            try FileManager.default.setAttributes([.creationDate: date, .modificationDate: date], ofItemAtPath: url.path(percentEncoded: false))
            return url
        }
        let left = try file("left.txt", hours: 30, in: folder), recent = try file("recent.txt", hours: 20, in: folder)
        let kept = try file("kept.txt", hours: 30, in: folder), outside = try file("outside.txt", hours: 30, in: other)
        // On the shelf under its old name: its bookmark still finds it.
        let before = try file("before.txt", hours: 30, in: folder), renamed = folder.appendingPathComponent("renamed.txt")
        let bookmark = try #require(ShelfFiles.bookmark(for: before))
        try FileManager.default.moveItem(at: before, to: renamed)
        let inside = folder.appendingPathComponent("folder")
        try FileManager.default.createDirectory(at: inside, withIntermediateDirectories: true)
        let nested = try file("nested.txt", hours: 30, in: inside)
        func entry(_ url: URL, _ bookmark: Data? = nil) -> (item: ShelfItem, bookmark: Data?) {
            (ShelfItem(id: UUID(), url: url, addedAt: now, displayName: url.lastPathComponent), bookmark)
        }
        ShelfFiles.clearLeft(in: folder, besides: [entry(kept), entry(before, bookmark)], now: now)
        #expect(!FileManager.default.fileExists(atPath: left.path(percentEncoded: false)))
        for url in [recent, kept, renamed, nested, outside] {
            #expect(FileManager.default.fileExists(atPath: url.path(percentEncoded: false)), "\(url.lastPathComponent)")
        }
    }

    /// Move to … the folder they are in already: they stay, under their own names.
    @Test func filesAlreadyInTheFolderStay() throws {
        let from = try folder(), to = try folder()
        defer { [from, to].forEach { try? FileManager.default.removeItem(at: $0) } }
        let there = to.appendingPathComponent("a.txt"), coming = from.appendingPathComponent("a.txt")
        for url in [there, coming] { try "a".write(to: url, atomically: true, encoding: .utf8) }
        let moved = ShelfTools.run(.move, on: [there, coming], destination: to)
        #expect(moved.map(\.lastPathComponent) == ["a.txt", "a 2.txt"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: to.path(percentEncoded: false)).sorted() == ["a 2.txt", "a.txt"])
    }

    @Test func filesTheUserDroppedAreNeverDeleted() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("mine.txt")
        try "mine".write(to: file, atomically: true, encoding: .utf8)
        let defaults = try #require(UserDefaults(suiteName: "ShelfMoreTests.\(UUID().uuidString)"))
        let shelf = ShelfStore(defaults: defaults)
        shelf.add([file])
        shelf.clear()
        #expect(FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))
    }

    @Test func expiredFilesLeaveTheShelf() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("a.txt")
        try "a".write(to: file, atomically: true, encoding: .utf8)
        let defaults = try #require(UserDefaults(suiteName: "ShelfMoreTests.\(UUID().uuidString)"))
        let shelf = ShelfStore(defaults: defaults)
        shelf.add([file])
        shelf.removeExpired(lifetime: ShelfClearing.afterHour.lifetime, now: .now.addingTimeInterval(1_800))
        #expect(shelf.items.count == 1)
        shelf.removeExpired(lifetime: ShelfClearing.afterHour.lifetime, now: .now.addingTimeInterval(7_200))
        #expect(shelf.items.isEmpty)
        shelf.add([file])
        shelf.removeExpired(lifetime: ShelfClearing.never.lifetime, now: .distantFuture)
        #expect(shelf.items.count == 1)
    }

    @Test func picturesAreConvertedAndHalvedAsCopies() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let picture = try png(40, in: folder)
        let jpeg = try #require(ShelfTools.run(.convert(.jpeg), on: [picture], destination: nil).first)
        #expect(jpeg.pathExtension == "jpg")
        let half = try #require(ShelfTools.run(.halveImages, on: [picture], destination: nil).first)
        let rep = try #require(NSBitmapImageRep(data: Data(contentsOf: half)))
        #expect(rep.pixelsWide == 20)
        #expect(FileManager.default.fileExists(atPath: picture.path(percentEncoded: false)))
        #expect(ShelfTools.tools(for: [picture]).contains(.convert(.jpeg)))
        #expect(!ShelfTools.tools(for: [picture]).contains(.convert(.png)))
    }

    @Test func filesAreCompressedAndPDFsCombined() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        var pdfs: [URL] = []
        for name in ["one", "two"] {
            let document = PDFDocument()
            document.insert(PDFPage(), at: 0)
            let url = folder.appendingPathComponent("\(name).pdf")
            #expect(document.write(to: url))
            pdfs.append(url)
        }
        let merged = try #require(ShelfTools.run(.mergePDFs, on: pdfs, destination: nil).first)
        #expect(PDFDocument(url: merged)?.pageCount == 2)
        let zip = try #require(ShelfTools.run(.compress, on: pdfs, destination: nil).first)
        #expect(zip.pathExtension == "zip")
        #expect(((try? zip.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) > 0)
    }
}
