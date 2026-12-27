import AppKit
import SwiftUI
import Testing
@testable import NotchIslandKit

/// More of the website's pictures, beside `SiteScenes`: one widget restyled as Customize can, Settings' Storage page with
/// made-up sizes, and the Lock Screen's player. `NI_PARTS=/tmp/parts NI_APPEARANCE=dark Scripts/test.sh --filter SiteParts`
@MainActor @Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["NI_PARTS"] != nil, "writes the website's pictures: NI_PARTS=<folder>"))
struct SiteParts {
    /// Sizes as an American Mac writes them ("83.5 GB"): read by the formatter from the process's own settings.
    init() { UserDefaults.standard.setVolatileDomain(["AppleLocale": "en_US", "AppleLanguages": ["en"]], forName: UserDefaults.argumentDomain) }

    static func folder() throws -> URL {
        let url = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["NI_PARTS"]))
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func shoot(_ name: String, _ size: CGSize, scale: CGFloat = 4, _ model: AppModel, wait: Double = 0.8, @ViewBuilder _ view: () -> some View) async throws {
        let host = NSHostingView(rootView: view().frame(width: size.width, height: size.height).environment(model)
            .environment(\.widgetDate, SitePictures.date).environment(\.locale, Locale(identifier: "en_GB@hours=h23"))
            .environment(\.timeZone, TimeZone(identifier: "Europe/Budapest")!).environment(\.colorScheme, .dark))
        let window = SiteScenes.SharpWindow(contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        (window.isOpaque, window.backgroundColor, window.appearance) = (false, .clear, NSAppearance(named: .darkAqua))
        window.contentView = host
        host.frame = CGRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .seconds(wait))
        host.layoutSubtreeIfNeeded()
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale), bitsPerSample: 8,
                                                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        SiteScenes.pickedSegments(of: host, into: rep)
        try WidgetSnapshotTests.png(try #require(rep.cgImage)).write(to: try folder().appending(path: name + ".png"))
        print("part \(name) \(Int(size.width))x\(Int(size.height))")
        window.contentView = nil
        window.close()
    }

    /// Now Playing as it comes, and as anyone could make it in Customize.
    static let looks: [(String, (inout IslandWidget) -> Void)] = [
        ("plain", { _ in }),
        ("poster", {
            $0.imageLooks[.artwork] = ImageLook(fit: .fill, opacity: 0.55)
            var title = TextStyle(); (title.design, title.isBold, title.size) = (.serif, true, 24); $0.textStyles[.trackInfo] = title
            var artist = TextStyle(); (artist.design, artist.isItalic, artist.size) = (.serif, true, 14); $0.textStyles[.artist] = artist
        }),
        ("glass", {
            $0.background = .tinted; $0.backgroundOpacity = 0.6
            var look = ButtonLook(); (look.material, look.shape, look.fill, look.fillColor, look.iconFill, look.iconColor) = (.solid, .capsule, .colour, .rgb(1, 1, 1), .colour, .rgb(0.55, 0.1, 0.35))
            for part in [ElementID.playbackButtons, .previousButton, .nextButton] { $0.buttonLooks[part] = look }
            var bar = ProgressLook(); (bar.fillColor, bar.knob) = (.custom(.rgb(1, 1, 1)), .circle); $0.progressLooks[.progress] = bar
            var title = TextStyle(); title.color = .custom(.rgb(1, 1, 1)); $0.textStyles[.trackInfo] = title
        }),
        ("mono", {
            $0.background = .none
            let green = IslandTheme.RGB.rgb(0.36, 0.95, 0.5)
            for part in [ElementID.trackInfo, .artist, .elapsedTime, .remainingTime] { var style = TextStyle(); (style.design, style.color) = (.monospaced, .custom(green)); $0.textStyles[part] = style }
            var look = ButtonLook(); (look.material, look.corners, look.fill, look.iconFill, look.iconColor) = (.solid, .sharp, .plate, .colour, green)
            for part in [ElementID.playbackButtons, .previousButton, .nextButton] { $0.buttonLooks[part] = look }
            var bar = ProgressLook(); (bar.fillColor, bar.ends, bar.barThickness) = (.custom(green), .sharp, 1); $0.progressLooks[.progress] = bar
        }),
        ("sunny", {
            $0.background = .tinted; $0.backgroundColor = .rgb(1, 0.72, 0.12); $0.backgroundOpacity = 0.9
            let ink = IslandTheme.RGB.rgb(0.16, 0.08, 0.02)
            for part in [ElementID.trackInfo, .artist, .elapsedTime, .remainingTime] { var style = TextStyle(); (style.design, style.isBold, style.color) = (.rounded, true, .custom(ink)); $0.textStyles[part] = style }
            var look = ButtonLook(); (look.material, look.fill, look.fillColor, look.iconFill, look.iconColor) = (.solid, .colour, ink, .colour, .rgb(1, 0.8, 0.3))
            for part in [ElementID.playbackButtons, .previousButton, .nextButton] { $0.buttonLooks[part] = look }
            var bar = ProgressLook(); (bar.fillColor, bar.trackColor, bar.knob) = (.custom(ink), .custom(.rgb(0.85, 0.55, 0.05)), .square); $0.progressLooks[.progress] = bar
        }),
        ("bare", { $0.background = .none; $0.options.subtract([.artwork, .progress])
            var title = TextStyle(); title.color = .custom(.rgb(1, 1, 1)); $0.textStyles[.trackInfo] = title }),
    ]

    @Test func looks() async throws {
        let model = AppModel()
        model.media.injectDemo(SiteScenes.song, playing: true)
        try await Task.sleep(for: .seconds(1))
        let layout = IslandLayout(notch: CGSize(width: 185, height: 32), scale: .standard)
        let geometry = WidgetBoardGeometry(size: WidgetsSettingsPage.boardSize(layout), grid: .standard)
        let rect = GridRect(column: 1, row: 0, width: 7, height: 3), size = geometry.frame(for: rect).size
        for (name, change) in Self.looks {
            var widget = IslandWidget(kind: .nowPlaying, frame: rect, options: IslandWidgetKind.nowPlaying.defaultOptions)
            change(&widget)
            try await Self.shoot("look-" + name, size, model) {
                IslandWidgetView(widget: widget, size: size)
                    .environment(\.isWidgetPreview, true)
                    .environment(\.widgetBoard, WidgetBoardShape(grid: .standard, cornerRadius: ConcentricGeometry.boardCornerRadius(layout)))
            }
        }
    }

    @Test func storage() async throws {
        let gigabyte = 1_000_000_000.0
        let sizes = ["caches": 18.4, "derived-data": 23.7, "device-support": 11.2, "ios-updates": 8.6, "developer-caches": 6.3, "logs": 1.4, "messages-temporary": 4.8, "trash": 9.1,
                     "ios-backups": 41.5, "simulators": 7.9, "archives": 5.2, "apps": 62.3, "pictures": 88.6, "documents": 34.1, "movies": 27.4, "downloads": 12.8, "music": 9.7,
                     "message-attachments": 13.2, "macos-assets": 15.8, "spotlight-index": 3.1, "swap": 4.3].mapValues { Int64($0 * gigabyte) }
        let report = StorageReport.sample(sizes, capacity: Int64(494.4 * gigabyte), available: Int64(38.6 * gigabyte)), size = CGSize(width: 1040, height: 640)
        for (name, topic) in [("storage", StoragePage.Topic.overview), ("storage-safe", .filler), ("storage-think", .notice)] {
            try await Self.shoot(name, size, scale: 2.5, AppModel(), wait: 1.2) {
                StoragePage(report: report, opening: topic) {}.padding(14).environment(\.infoCardRadius, 16).environment(\.controlActiveState, .key)
            }
        }
    }

    @Test func lockScreen() async throws {
        let model = AppModel(), size = LockScreenLayout.card(model.layout)
        model.media.injectDemo(SiteScenes.song, playing: true)
        try await Task.sleep(for: .seconds(1))
        try await Self.shoot("lockcard", size, model) { LockScreenCard(size: size, pill: .song).foregroundStyle(.white) }
    }
}
