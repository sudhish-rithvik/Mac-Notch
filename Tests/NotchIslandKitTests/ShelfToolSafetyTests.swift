import AppKit
import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import Testing
import UniformTypeIdentifiers
@testable import NotchIslandKit

@Suite struct ShelfToolSafetyTests {
    func inFolder(_ body: (URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ShelfToolSafetyTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(folder)
    }

    func names(_ folder: URL) throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() }

    @Test func compressingWithAFileThatIsGoneMakesNoArchive() throws {
        try inFolder { folder in
            let file = folder.appendingPathComponent("a.txt")
            try "a".write(to: file, atomically: true, encoding: .utf8)
            #expect(ShelfTools.run(.compress, on: [file, folder.appendingPathComponent("gone.txt")], destination: nil).isEmpty)
            #expect(try names(folder) == ["a.txt"])
        }
    }

    @Test func twoFilesOfOneNameAreBothInTheArchive() throws {
        try inFolder { folder in
            let files = try ["one", "two"].map { name in
                let inner = folder.appendingPathComponent(name)
                try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)
                let file = inner.appendingPathComponent("same.txt")
                try name.write(to: file, atomically: true, encoding: .utf8)
                return file
            }
            let archive = try #require(ShelfTools.run(.compress, on: files, destination: nil).first)
            let list = Process(), pipe = Pipe()
            list.executableURL = URL(fileURLWithPath: "/usr/bin/zipinfo")
            list.arguments = ["-1", archive.path]
            list.standardOutput = pipe
            try list.run()
            let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            #expect(text.contains("same.txt") && text.contains("same 2.txt"))
        }
    }

    @Test func mergingWithALockedPDFMakesNone() throws {
        try inFolder { folder in
            func pdf(_ name: String, password: String? = nil) throws -> URL {
                let document = PDFDocument()
                document.insert(PDFPage(), at: 0)
                let url = folder.appendingPathComponent(name)
                try #require(document.write(to: url, withOptions: password.map { [.userPasswordOption: $0, .ownerPasswordOption: $0] } ?? [:]))
                return url
            }
            let open = try pdf("open.pdf"), locked = try pdf("locked.pdf", password: "secret")
            #expect(ShelfTools.run(.mergePDFs, on: [open, locked], destination: nil).isEmpty)
            #expect(try names(folder) == ["locked.pdf", "open.pdf"])
        }
    }

    /// Four corners of four colours, so that each of the eight ways differs.
    private func corners() throws -> CGImage {
        let context = try #require(CGContext(data: nil, width: 40, height: 20, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        for (rect, color) in [(CGRect(x: 0, y: 0, width: 20, height: 10), CGColor(red: 1, green: 0, blue: 0, alpha: 1)),
                              (CGRect(x: 20, y: 0, width: 20, height: 10), CGColor(red: 0, green: 1, blue: 0, alpha: 1)),
                              (CGRect(x: 0, y: 10, width: 20, height: 10), CGColor(red: 0, green: 0, blue: 1, alpha: 1)),
                              (CGRect(x: 20, y: 10, width: 20, height: 10), CGColor(red: 1, green: 1, blue: 1, alpha: 1))] {
            context.setFillColor(color)
            context.fill(rect)
        }
        return try #require(context.makeImage())
    }

    private func picture(_ url: URL) throws -> CGImage {
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    /// The colour in the middle of each quarter, each channel as on or off.
    private func quarters(_ image: CGImage) throws -> [[Bool]] {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try #require(CGContext(data: &bytes, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return [(1, 1), (3, 1), (1, 3), (3, 3)].map { x, y in
            let at = (image.height * y / 4 * image.width + image.width * x / 4) * 4
            return (0..<3).map { bytes[at + $0] > 127 }
        }
    }

    @Test(arguments: 1...8) func aTurnedPhotoComesOutUpright(_ orientation: Int) throws {
        try inFolder { folder in
            let photo = folder.appendingPathComponent("photo.jpg")
            let destination = try #require(CGImageDestinationCreateWithURL(photo as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(destination, try corners(), [kCGImagePropertyOrientation: orientation,
                                                                   kCGImageDestinationLossyCompressionQuality: 1] as CFDictionary)
            try #require(CGImageDestinationFinalize(destination))
            let source = try #require(CGImageSourceCreateWithURL(photo as CFURL, nil))
            let wanted = try #require(CGImageSourceCreateThumbnailAtIndex(
                source, 0,
                [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                 kCGImageSourceThumbnailMaxPixelSize: 40] as CFDictionary))
            let made = try #require(ShelfTools.run(.convert(.png), on: [photo], destination: nil).first)
            let image = try picture(made)
            #expect((image.width, image.height) == (wanted.width, wanted.height))
            #expect(try quarters(image) == quarters(wanted))
        }
    }

    @Test func whatWasClearIsWhiteInAJPEG() throws {
        try inFolder { folder in
            let context = try #require(CGContext(data: nil, width: 20, height: 20, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            let clear = folder.appendingPathComponent("clear.png")
            let destination = try #require(CGImageDestinationCreateWithURL(clear as CFURL, UTType.png.identifier as CFString, 1, nil))
            let empty = try #require(context.makeImage())
            CGImageDestinationAddImage(destination, empty, nil)
            try #require(CGImageDestinationFinalize(destination))
            let made = try #require(ShelfTools.run(.convert(.jpeg), on: [clear], destination: nil).first)
            let image = try picture(made)
            #expect(try quarters(image).allSatisfy { $0 == [true, true, true] })
        }
    }
}
