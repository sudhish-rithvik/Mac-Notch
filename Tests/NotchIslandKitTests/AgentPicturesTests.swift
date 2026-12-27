import AppKit
import SwiftUI
import Testing
@testable import NotchIslandKit

/// Settings' two pictures of the agents, as the switches under them have them; to look at: `NI_INSPECT=<folder> Scripts/test.sh --filter AgentPicturesTests`.
@MainActor @Suite struct AgentPicturesTests {
    private static let settings: [(String, AgentSettings)] = {
        func with(_ change: (inout AgentSettings) -> Void) -> AgentSettings { var settings = AgentSettings(); change(&settings); return settings }
        return [("all", AgentSettings()), ("notBusy", with { $0.showsBusy = false }), ("one", with { $0.showsSeveral = false }), ("music", with { $0.besideMusic = false }),
                ("off", with { ($0.showsWorking, $0.showsRows) = (false, false) }), ("noWords", with { $0.showsSaid = false }), ("noMachine", with { $0.showsMachine = false })]
    }()

    @Test func theyFollowTheSwitches() throws {
        var beside: [String: [UInt8]] = [:], rows: [String: [UInt8]] = [:]
        for (name, settings) in Self.settings {
            beside[name] = try picture("beside-" + name) { AgentsBesidePicture(settings: settings) }
            rows[name] = try picture("rows-" + name) { AgentRowsPicture(settings: settings) }
        }
        for name in ["notBusy", "one", "music"] { #expect(differ(beside[name], beside["all"]), "\(name)") }
        #expect(!differ(beside["off"], beside["music"]) && !differ(beside["noWords"], beside["all"]))
        for name in ["off", "noWords", "noMachine"] { #expect(differ(rows[name], rows["all"]), "\(name)") }
        #expect(!differ(rows["one"], rows["all"]))
    }

    /// Every live activity has its photograph over each drawn desktop, in each surface style or black for all.
    @Test func everyActivityIsPhotographed() throws {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "Support/SettingsPictures")
        let files = Set(try FileManager.default.contentsOfDirectory(atPath: folder.path))
        for activity in PictureActivity.allCases where activity != .idle {
            for desktop in ["system", "systemLight", "checkerboard"] {
                let inAll = IslandGlassStyle.allCases.allSatisfy { files.contains("activity-\(desktop)-\($0.rawValue)-\(activity.rawValue).jpg") }
                #expect(inAll || files.contains("activity-\(desktop)-black-\(activity.rawValue).jpg"), "\(activity) over \(desktop)")
            }
        }
        #expect(AppCommand.parse(URL(string: "notchisland://demo/settingsscroll?y=1200")!) == .demo(.settingsScroll(1200)))
        #expect(AppCommand.parse(URL(string: "notchisland://demo/settingsscroll?y=nan")!) == nil)
    }

    /// To the eye: the same picture drawn twice is off by 1 in 255 here and there.
    private func differ(_ a: [UInt8]?, _ b: [UInt8]?) -> Bool {
        guard let a, let b, a.count == b.count else { return true }
        return zip(a, b).count { abs(Int($0) - Int($1)) > 8 } > 40
    }

    private func picture(_ name: String, @ViewBuilder _ view: () -> some View) throws -> [UInt8] {
        let renderer = ImageRenderer(content: view().environment(AppModel()).environment(\.locale, Locale(identifier: "en_US")).environment(\.colorScheme, .dark))
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        if let folder = ProcessInfo.processInfo.environment["NI_INSPECT"] {
            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
        }
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try #require(CGContext(data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return pixels
    }
}
