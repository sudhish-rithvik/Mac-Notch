import AppKit
import SwiftUI
import Testing
@testable import NotchIslandKit

/// The website's pictures of the island itself (`website/media/stage`): the app's own view in each state, with
/// made-up content, drawn on nothing so the page can lay it over a desktop. On the Black look, since Liquid Glass is
/// only drawn on a screen. Only with `NI_SCENES=<folder>` set (`NI_SCENE=name,name`: only those):
/// `NI_SCENES=/tmp/scenes NI_APPEARANCE=dark NI_GLASS_TINT=0 Scripts/test.sh --filter SiteScenes`, then
/// `node Scripts/site-film/pictures.mjs /tmp/scenes`
@MainActor @Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["NI_SCENES"] != nil, "writes the website's pictures: NI_SCENES=<folder>"))
struct SiteScenes {
    /// Four pixels to a point, whatever the screen has.
    final class SharpWindow: NSWindow {
        override var backingScaleFactor: CGFloat { 4 }
        /// Controls as in a window being used.
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
    }

    struct Scene {
        var name: String
        var presentation: IslandPresentation
        var prepare: (AppModel) -> Void = { _ in }
        var wait = 0.6
        /// The panel's cells: fewer, larger widgets for the page on a phone.
        var panel = PanelSettings()
        /// Drawn from its layers: a line being sung is one.
        var isLayers = false
        var theme = IslandTheme.default
        /// Its widgets show what `prepare` put into the app (the drawn cover), not the gallery's sample.
        var isLive = false
    }

    /// As narrow as the panel gets beside a notch: what a phone's screen can show large enough to read.
    static let phone = PanelSettings(cell: 40, gap: 8, columns: 9, rows: 6)
    static let phoneSearch = PanelSettings(cell: 40, gap: 8, columns: 9, rows: 3)
    static let tall = PanelSettings(cell: 40, gap: 8, columns: 9, rows: 6)

    static func widgets(_ all: [(IslandWidgetKind, GridRect)], on panel: PanelSettings = PanelSettings()) -> WidgetBoard {
        WidgetBoard(widgets: all.map { IslandWidget(kind: $0.0, frame: $0.1, options: $0.0.defaultOptions) }, grid: panel.grid)
    }

    static let phoneBoard = widgets([
        (.nowPlaying, GridRect(column: 0, row: 0, width: 6, height: 3)),
        (.battery, GridRect(column: 6, row: 0, width: 3, height: 2)),
        (.volume, GridRect(column: 6, row: 2, width: 3, height: 1)),
        (.monthCalendar, GridRect(column: 0, row: 3, width: 5, height: 2)),
        (.systemStats, GridRect(column: 5, row: 3, width: 4, height: 2)),
        (.wifi, GridRect(column: 0, row: 5, width: 1, height: 1)),
        (.bluetooth, GridRect(column: 1, row: 5, width: 1, height: 1)),
        (.darkMode, GridRect(column: 2, row: 5, width: 1, height: 1)),
        (.keepAwake, GridRect(column: 3, row: 5, width: 1, height: 1)),
        (.worldClock, GridRect(column: 4, row: 5, width: 5, height: 1)),
    ], on: phone)

    /// Which app used the battery, and how much each day did.
    static let batteryBoard = widgets([
        (.appUsage, GridRect(column: 0, row: 0, width: 6, height: 3)),
        (.batteryUsage, GridRect(column: 6, row: 0, width: 6, height: 3)),
    ])
    static let phoneBatteryBoard = widgets([
        (.appUsage, GridRect(column: 0, row: 0, width: 6, height: 3)),
        (.battery, GridRect(column: 6, row: 0, width: 3, height: 2)),
        (.batteryCycles, GridRect(column: 6, row: 2, width: 3, height: 1)),
        (.batteryUsage, GridRect(column: 0, row: 3, width: 5, height: 3)),
        (.batteryHealth, GridRect(column: 5, row: 3, width: 4, height: 2)),
        (.batteryTemperature, GridRect(column: 5, row: 5, width: 4, height: 1)),
    ], on: phone)

    /// The player with the song's words beside it.
    static func playerBoard(_ width: Int, on panel: PanelSettings = PanelSettings()) -> WidgetBoard {
        WidgetBoard(widgets: [IslandWidget(kind: .nowPlaying, frame: GridRect(column: 0, row: 0, width: width, height: 3),
                                           options: IslandWidgetKind.nowPlaying.defaultOptions.union([.lyrics]))], grid: panel.grid)
    }

    static let narrow = widgets([(.nowPlaying, GridRect(column: 0, row: 0, width: 6, height: 3)), (.monthCalendar, GridRect(column: 6, row: 0, width: 3, height: 2)),
                                 (.volume, GridRect(column: 6, row: 2, width: 3, height: 1))], on: phoneSearch)
    static let board = WidgetBoard(widgets: [
        (IslandWidgetKind.nowPlaying, GridRect(column: 0, row: 0, width: 6, height: 3)),
        (.monthCalendar, GridRect(column: 6, row: 0, width: 4, height: 2)),
        (.battery, GridRect(column: 10, row: 0, width: 2, height: 2)),
        (.wifi, GridRect(column: 6, row: 2, width: 1, height: 1)),
        (.bluetooth, GridRect(column: 7, row: 2, width: 1, height: 1)),
        (.darkMode, GridRect(column: 8, row: 2, width: 1, height: 1)),
        (.keepAwake, GridRect(column: 9, row: 2, width: 1, height: 1)),
        (.volume, GridRect(column: 10, row: 2, width: 2, height: 1)),
    ].map { IslandWidget(kind: $0.0, frame: $0.1, options: $0.0.defaultOptions) })

    static let timerBoard = WidgetBoard(widgets: [
        (IslandWidgetKind.timer, GridRect(column: 0, row: 0, width: 7, height: 3)),
        (.stopwatch, GridRect(column: 7, row: 0, width: 5, height: 2)),
        (.worldClock, GridRect(column: 7, row: 2, width: 5, height: 1)),
    ].map { IslandWidget(kind: $0.0, frame: $0.1, options: $0.0.defaultOptions) })

    static var song: NowPlayingItem {
        var song = SampleSong.item
        // Drawn for the page (Scripts/site-film/cover.mjs); the app's own sample cover is a plain gradient.
        song.artworkData = try? Data(contentsOf: URL(filePath: #filePath).appending(path: "../../../website/media/cover.png").standardizedFileURL)
        return song
    }

    static func power(_ level: Int, charging: Bool, minutes: Int) -> PowerState {
        PowerState(hasBattery: true, level: level, isCharging: charging, isPluggedIn: charging, isCharged: false, minutesRemaining: minutes, isLowPowerMode: false)
    }

    /// Four files made here, so the shelf shows nothing of the user's.
    static func shelfFiles() throws -> [URL] {
        let folder = FileManager.default.temporaryDirectory.appending(path: "notchisland-site-shelf", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func document(_ name: String) throws -> URL {
            let url = folder.appending(path: name)
            let page = VStack(alignment: .leading, spacing: 14) {
                Text("Weekend plan").font(.system(size: 34, weight: .bold))
                ForEach(0..<9, id: \.self) { row in
                    RoundedRectangle(cornerRadius: 3).fill(.black.opacity(0.16)).frame(width: [420, 380, 440, 250, 0, 430, 400, 440, 300][row], height: 9)
                }
            }.padding(56).frame(width: 595, height: 780, alignment: .topLeading).background(.white)
            ImageRenderer(content: page).render { size, draw in
                var box = CGRect(origin: .zero, size: size)
                guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
                context.beginPDFPage(nil); draw(context); context.endPDFPage(); context.closePDF()
            }
            return url
        }
        let notes = folder.appending(path: "Packing list.txt")
        try "Tent\nTorch\nWalking shoes\nMaps\n".write(to: notes, atomically: true, encoding: .utf8)
        /// The page's own drawings (Scripts/site-film/photos.mjs).
        func photo(_ name: String, _ file: String) throws -> URL {
            let url = folder.appending(path: name), from = URL(filePath: #filePath).appending(path: "../../../website/media/files/\(file)").standardizedFileURL
            try Data(contentsOf: from).write(to: url)
            return url
        }
        return [try photo("Balloon.jpg", "balloon.jpg"), try document("Weekend plan.pdf"), try photo("Ticket.jpg", "ticket.jpg"), notes]
    }

    static func copies() -> [ClipboardItem] {
        func ago(_ minutes: Double) -> Date { .now.addingTimeInterval(-minutes * 60) }
        return [
            ClipboardItem(text: "Shall we say 10:30 at the station?", copied: ago(1), sourceBundleID: "com.apple.MobileSMS", sourceName: "Messages"),
            ClipboardItem(text: "https://www.apple.com/macbook-pro", copied: ago(6), sourceBundleID: "com.apple.Safari", sourceName: "Safari"),
            ClipboardItem(text: "#5B8CFF", copied: ago(14), sourceBundleID: "com.apple.freeform", sourceName: "Freeform"),
            ClipboardItem(text: "1 Infinite Loop, Cupertino, CA 95014", copied: ago(48), sourceBundleID: "com.apple.AddressBook", sourceName: "Contacts"),
            ClipboardItem(text: "Tent, torch, walking shoes, maps", copied: ago(130), sourceBundleID: "com.apple.Notes", sourceName: "Notes"),
        ]
    }

    static let answer = SiriReply(blocks: [
        .paragraph([SiriRun(text: "The "), SiriRun(text: "Moon", link: true), SiriRun(text: " is on average "), SiriRun(text: "384,400 km", bold: true),
                    SiriRun(text: " away from "), SiriRun(text: "Earth", link: true),
                    SiriRun(text: ". It comes as close as 363,300 km and goes as far as 405,500 km, because its path round Earth is an ellipse.")], heading: false),
        .sources(["nasa.gov", "+3"]),
        .buttons(["Show More"]),
    ])

    static func scenes() throws -> [Scene] {
        let files = try shelfFiles()
        func search(_ text: String, _ model: AppModel) {
            model.assistant.begin()
            model.assistant.query = text
        }
        func player(_ model: AppModel, on board: WidgetBoard) {
            model.widgets.replace(with: board)
            model.lyrics.start(model)
            model.media.injectDemo(song, playing: true)
            model.media.send(.seek(LyricsDemo.pictureStart))
            model.lyrics.demo(LyricsDemo())
        }
        /// These alone: the test's own shelf keeps what an earlier run put on it.
        func shelve(_ model: AppModel) {
            for item in model.shelf.items { model.shelf.remove(item.id) }
            model.shelf.add(files)
        }
        func agents(_ demo: AgentDemo, _ model: AppModel) {
            model.agents.hooks.isFree = { true }
            model.agents.demo(demo)
            model.liveItems = model.currentLiveItems
        }
        func meeting(_ model: AppModel) {
            let time = Calendar.current.date(bySettingHour: 9, minute: 41, second: 0, of: Date()) ?? Date()
            model.meetings.hooks.isFree = { true }
            model.meetings.hooks.isUp = { true }
            // Join's tinted glass empties the whole picture offscreen, so the event comes without its call; the page
            // puts the camera and the button where the app has them.
            var event = MeetingDemo().event(now: time)
            (event.call, event.location) = (nil, "Zoom")
            model.meetings.demo([event], lead: MeetingDemo().minutes, duration: 60, now: time)
        }
        return [
            Scene(name: "home", presentation: .expanded(.home)) { $0.widgets.replace(with: board) },
            Scene(name: "home-phone", presentation: .expanded(.home), prepare: { $0.widgets.replace(with: phoneBoard) }, panel: phone),
            Scene(name: "battery", presentation: .expanded(.home)) { $0.widgets.replace(with: batteryBoard) },
            Scene(name: "battery-phone", presentation: .expanded(.home), prepare: { $0.widgets.replace(with: phoneBatteryBoard) }, panel: phone),
            Scene(name: "agentrows", presentation: .expanded(.home)) { $0.widgets.replace(with: board); agents(.several, $0) },
            Scene(name: "agentask", presentation: .banner(.agentRequest)) { agents(.command, $0) },
            Scene(name: "agentdone", presentation: .banner(.agentNotice)) { agents(.done, $0) },
            Scene(name: "agentsmany", presentation: .compact(.agents(3))) { agents(.several, $0) },
            Scene(name: "meeting", presentation: .banner(.meeting), prepare: meeting),
            Scene(name: "lyrics", presentation: .compact(.lyrics), prepare: {
                $0.lyrics.start($0)
                $0.media.injectDemo(song, playing: true)
                $0.media.send(.seek(LyricsDemo.pictureStart))
                $0.lyrics.demo(LyricsDemo())
            }, wait: 1.5, isLayers: true),
            Scene(name: "player", presentation: .expanded(.home), prepare: { player($0, on: playerBoard(12)) }, wait: 1.5, isLayers: true),
            Scene(name: "player-phone", presentation: .expanded(.home), prepare: { player($0, on: playerBoard(9, on: phoneSearch)) }, wait: 1.5, panel: phoneSearch, isLayers: true),
            Scene(name: "search-phone", presentation: .assistant(.search(3)), prepare: { search("saf", $0) }, wait: 2.5, panel: phoneSearch),
            Scene(name: "sum-phone", presentation: .assistant(.search(1)), prepare: { search("200 + 10%", $0) }, wait: 2, panel: phoneSearch),
            Scene(name: "zone-phone", presentation: .assistant(.search(1)), prepare: { search("15:00 london in budapest", $0) }, wait: 2, panel: phoneSearch),
            Scene(name: "emoji-phone", presentation: .assistant(.list), prepare: { $0.assistant.begin(); $0.assistant.open(.emoji); $0.assistant.query = "party" }, wait: 2, panel: phoneSearch),
            Scene(name: "music", presentation: .compact(.nowPlaying)) { $0.media.injectDemo(song, playing: true) },
            Scene(name: "track", presentation: .banner(.trackTitle)) { $0.media.injectDemo(song, playing: true) },
            Scene(name: "volume", presentation: .banner(.level(.volume))) { $0.levels.injectDemo(.volume, value: 0.6) },
            Scene(name: "volumepill", presentation: .banner(.levelPill(.volume))) { $0.levels.injectDemo(.volume, value: 0.6) },
            Scene(name: "brightness", presentation: .banner(.level(.brightness))) { $0.levels.injectDemo(.brightness, value: 0.75) },
            Scene(name: "airpods", presentation: .banner(.airPods(AirPodsInfo(name: "AirPods Pro", model: .airPodsPro, left: 80, right: 82, chargingCase: 86)))),
            Scene(name: "noise", presentation: .banner(.airPods(AirPodsInfo(name: "AirPods Pro", model: .airPodsPro, left: 80, right: 82, chargingCase: 86, listeningMode: .transparency)))),
            Scene(name: "anchor", presentation: .banner(.anchorTarget)),
            Scene(name: "power", presentation: .banner(.power(.connected))) { $0.power.injectDemo(power(76, charging: true, minutes: 72), event: nil) },
            Scene(name: "low", presentation: .banner(.power(.low(threshold: 10)))) { $0.power.injectDemo(power(10, charging: false, minutes: 38), event: nil) },
            Scene(name: "timer", presentation: .compact(.timer)) { $0.timers.start(duration: 24 * 60 + 9) },
            Scene(name: "timerdone", presentation: .banner(.timerFinished)) { $0.timers.start(duration: 25 * 60) },
            Scene(name: "timerpage", presentation: .expanded(.timer)) { $0.boards.store(for: .timer).replace(with: timerBoard) },
            Scene(name: "stopwatch", presentation: .compact(.stopwatch)),
            Scene(name: "recording", presentation: .compact(.recording)) { $0.recorder.demo(true) },
            Scene(name: "drop", presentation: .banner(.dropTarget)),
            Scene(name: "shelf", presentation: .expanded(.shelf), prepare: { shelve($0) }, wait: 2.5),
            Scene(name: "shelf-phone", presentation: .expanded(.shelf), prepare: { shelve($0) }, wait: 2.5, panel: phoneSearch),
            Scene(name: "shelfpreview-phone", presentation: .expanded(.shelf), prepare: { shelve($0); $0.shelf.preview = $0.shelf.items.first?.id }, wait: 3, panel: phoneSearch),
            Scene(name: "shelfticket-phone", presentation: .expanded(.shelf), prepare: { shelve($0); $0.shelf.preview = $0.shelf.items[2].id }, wait: 3, panel: phoneSearch),
            Scene(name: "shelfpreview", presentation: .expanded(.shelf), prepare: { shelve($0); $0.shelf.preview = $0.shelf.items.first?.id }, wait: 3),
            Scene(name: "shelfticket", presentation: .expanded(.shelf), prepare: { shelve($0); $0.shelf.preview = $0.shelf.items[2].id }, wait: 3),
            // Everything going on, a row each.
            // A call, a recording and an agent. Their buttons' tinted glass would empty the picture offscreen: the page's own are put
            // there (pictures.mjs), so the rows are drawn as an agent's.
            Scene(name: "live", presentation: .expanded(.home)) { model in
                model.widgets.replace(with: board); agents(.several, model)
                let rows = model.liveItems
                model.liveItems = Self.goingOn + rows.prefix(2)
            },
            Scene(name: "agentsall", presentation: .expanded(.home)) { $0.widgets.replace(with: board); agents(.many, $0) },
            Scene(name: "agentquestion", presentation: .banner(.agentRequest)) { agents(.question, $0) },
            Scene(name: "agentplan", presentation: .banner(.agentRequest)) { agents(.plan, $0) },
            Scene(name: "agentedit", presentation: .banner(.agentRequest)) { agents(.edit, $0) },
            Scene(name: "agentwork", presentation: .compact(.agents(1))) { agents(.working, $0) },
            // The same on a phone's page: a narrower panel, whose words can be read there.
            Scene(name: "live-phone", presentation: .expanded(.home), prepare: { model in
                model.widgets.replace(with: Self.narrow); agents(.several, model)
                let rows = model.liveItems
                model.liveItems = Self.goingOn + rows.prefix(2)
            }, panel: phoneSearch),
            Scene(name: "agentsall-phone", presentation: .expanded(.home), prepare: { $0.widgets.replace(with: Self.narrow); agents(.many, $0) }, panel: phoneSearch),
            Scene(name: "fans-phone", presentation: .expanded(.home), prepare: {
                $0.widgets.replace(with: widgets([(.fanControl, GridRect(column: 0, row: 0, width: 9, height: 3)), (.systemStats, GridRect(column: 0, row: 3, width: 9, height: 3))], on: Self.tall))
            }, wait: 1, panel: Self.tall),
            Scene(name: "set-power-phone", presentation: .expanded(.home), prepare: {
                $0.widgets.replace(with: widgets([(.fanControl, GridRect(column: 0, row: 0, width: 5, height: 3)), (.batteryUsage, GridRect(column: 5, row: 0, width: 4, height: 3)),
                                                  (.appUsage, GridRect(column: 0, row: 3, width: 4, height: 3)), (.systemStats, GridRect(column: 4, row: 3, width: 5, height: 3))], on: Self.tall))
            }, wait: 1, panel: Self.tall),
            Scene(name: "set-music-phone", presentation: .expanded(.home), prepare: { model in
                model.widgets.replace(with: widgets([(.nowPlaying, GridRect(column: 0, row: 0, width: 9, height: 3)), (.lyrics, GridRect(column: 0, row: 3, width: 9, height: 3))], on: Self.tall))
                model.lyrics.start(model); model.media.injectDemo(song, playing: true); model.media.send(.seek(LyricsDemo.pictureStart)); model.lyrics.demo(LyricsDemo())
            }, wait: 1.5, panel: Self.tall, isLayers: true),
            // One app, five islands.
            Scene(name: "set-music", presentation: .expanded(.home), prepare: { model in
                model.widgets.replace(with: widgets([(.nowPlaying, GridRect(column: 0, row: 0, width: 8, height: 3)), (.lyrics, GridRect(column: 8, row: 0, width: 4, height: 4)),
                                                     (.volume, GridRect(column: 0, row: 3, width: 5, height: 1)), (.soundOutput, GridRect(column: 5, row: 3, width: 3, height: 1))], on: PanelSettings(cell: 40, gap: 8, columns: 12, rows: 4)))
                model.lyrics.start(model); model.media.injectDemo(song, playing: true); model.media.send(.seek(LyricsDemo.pictureStart)); model.lyrics.demo(LyricsDemo())
            }, wait: 1.5, panel: PanelSettings(cell: 40, gap: 8, columns: 12, rows: 4), isLayers: true),
            Scene(name: "set-day", presentation: .expanded(.home), prepare: {
                $0.widgets.replace(with: widgets([(.upNext, GridRect(column: 0, row: 0, width: 5, height: 4)), (.monthCalendar, GridRect(column: 5, row: 0, width: 4, height: 2)),
                                                  (.analogClock, GridRect(column: 9, row: 0, width: 3, height: 3)), (.timer, GridRect(column: 5, row: 2, width: 4, height: 2)),
                                                  (.worldClock, GridRect(column: 9, row: 3, width: 3, height: 1))], on: PanelSettings(cell: 40, gap: 8, columns: 12, rows: 4)))
            }, wait: 1, panel: PanelSettings(cell: 40, gap: 8, columns: 12, rows: 4)),
            Scene(name: "set-power", presentation: .expanded(.home), prepare: {
                $0.widgets.replace(with: widgets([(.systemStats, GridRect(column: 0, row: 0, width: 6, height: 3)), (.fanControl, GridRect(column: 6, row: 0, width: 6, height: 3)),
                                                  (.appUsage, GridRect(column: 0, row: 3, width: 6, height: 3)), (.batteryChart, GridRect(column: 6, row: 3, width: 6, height: 3))], on: PanelSettings(cell: 40, gap: 8, columns: 12, rows: 6)))
            }, wait: 1, panel: PanelSettings(cell: 40, gap: 8, columns: 12, rows: 6)),
            Scene(name: "set-tiny", presentation: .expanded(.home), prepare: {
                $0.widgets.replace(with: widgets([(.nowPlaying, GridRect(column: 0, row: 0, width: 5, height: 2)), (.battery, GridRect(column: 5, row: 0, width: 2, height: 2)),
                                                  (.timer, GridRect(column: 7, row: 0, width: 2, height: 2))],
                                                 on: PanelSettings(cell: 40, gap: 8, columns: 9, rows: 2)))
            }, wait: 1, panel: PanelSettings(cell: 40, gap: 8, columns: 9, rows: 2)),
            Scene(name: "set-wide", presentation: .expanded(.home), prepare: {
                $0.widgets.replace(with: widgets([(.nowPlaying, GridRect(column: 0, row: 0, width: 6, height: 3)), (.systemStats, GridRect(column: 6, row: 0, width: 6, height: 3)), (.monthCalendar, GridRect(column: 12, row: 0, width: 6, height: 3)),
                                                  (.shelf, GridRect(column: 0, row: 3, width: 6, height: 2)), (.clipboard, GridRect(column: 6, row: 3, width: 6, height: 2)), (.batteryChart, GridRect(column: 12, row: 3, width: 6, height: 2))],
                                                 on: PanelSettings(cell: 38, gap: 8, columns: 18, rows: 5)))
            }, wait: 1, panel: PanelSettings(cell: 38, gap: 8, columns: 18, rows: 5)),
            Scene(name: "fans", presentation: .expanded(.home)) {
                $0.widgets.replace(with: widgets([(.fanControl, GridRect(column: 0, row: 0, width: 6, height: 3)), (.systemStats, GridRect(column: 6, row: 0, width: 6, height: 3))]))
            },
            Scene(name: "clipboard", presentation: .assistant(.rows(5)), prepare: {
                $0.assistant.clipboard = { copies() }
                $0.assistant.begin()
                $0.assistant.open(.clipboard)
            }, wait: 1.2),
            Scene(name: "search", presentation: .assistant(.search(3)), prepare: { search("saf", $0) }, wait: 2.5),
            Scene(name: "sum", presentation: .assistant(.search(1)), prepare: { search("200 + 10%", $0) }, wait: 2),
            Scene(name: "zone", presentation: .assistant(.search(1)), prepare: { search("15:00 london in budapest", $0) }, wait: 2),
            Scene(name: "emoji", presentation: .assistant(.list), prepare: { $0.assistant.begin(); $0.assistant.open(.emoji); $0.assistant.query = "party" }, wait: 2),
            Scene(name: "siri", presentation: .assistant(.answer(0)), prepare: {
                $0.assistant.begin()
                $0.assistant.showSample(answer)
            }, wait: 1.5),
        ]
    }

    @Test func pictures() async throws {
        let environment = ProcessInfo.processInfo.environment
        let folder = URL(fileURLWithPath: try #require(environment["NI_SCENES"]))
        let only = environment["NI_SCENE"].map { Set($0.split(separator: ",").map(String.init)) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for scene in try Self.scenes() where only?.contains(scene.name) ?? true {
            try await Self.shoot(scene, to: folder)
        }
    }

    static func fields(in view: NSView) -> [NSTextField] {
        ((view as? NSTextField).map { [$0] } ?? []) + view.subviews.flatMap(fields)
    }

    /// The desktops the page lays the island over, with a menu bar that makes room for it.
    @Test func desktops() throws {
        let folder = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["NI_SCENES"]))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let size = CGSize(width: 1280, height: 800)
        for light in [true, false] {
            // Without a menu bar for the top of the page, whose own bar is there.
            for room in [630, 400, 0] as [CGFloat] {
                let view = ZStack(alignment: .top) {
                    DefaultWallpaper(light: light)
                    if room > 0 {
                        PreviewMenuBar(height: 32, notchWidth: room, darkText: light, date: Calendar.current.date(bySettingHour: 9, minute: 41, second: 0, of: SitePictures.date))
                    }
                }
                .frame(width: size.width, height: size.height)
                .environment(\.colorScheme, .dark)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                let image = try #require(renderer.cgImage)
                try WidgetSnapshotTests.png(image).write(to: folder.appending(path: "desk-\(light ? "light" : "dark")-\(Int(room)).png"))
            }
        }
    }

    /// What is picked in a segmented bar is drawn by its glass, which only a screen shows: its symbol or word put
    /// where it is.
    static func pickedSegments(of host: NSView, into rep: NSBitmapImageRep) {
        func bars(_ view: NSView) -> [NSSegmentedControl] { ((view as? NSSegmentedControl).map { [$0] } ?? []) + view.subviews.flatMap(bars) }
        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        for bar in bars(host) where bar.selectedSegment >= 0 && !bar.isHiddenOrHasHiddenAncestor {
            // Drawn as wide as it wants to be, round the middle of its frame: with a width set for each segment, those,
            // else each as wide as what is in it, with the room left shared out evenly.
            let whole = max(bar.intrinsicContentSize.width, 1), left = (bar.bounds.width - whole) / 2
            let set = (0..<bar.segmentCount).map { bar.width(forSegment: $0) }
            let contents = (0..<bar.segmentCount).map { segment in
                bar.image(forSegment: segment)?.size.width ?? NSAttributedString(string: bar.label(forSegment: segment) ?? "", attributes: [.font: bar.font ?? .systemFont(ofSize: 11)]).size().width
            }
            let base = set.allSatisfy { $0 > 0 } ? set : contents
            let room = (whole - base.reduce(0, +)) / CGFloat(bar.segmentCount)
            let start = left + base[..<bar.selectedSegment].reduce(0) { $0 + $1 + room }, width = base[bar.selectedSegment] + room
            let picked = bar.convert(CGRect(x: start, y: 0, width: width, height: bar.bounds.height), to: host)
            let place = CGRect(x: picked.minX, y: host.isFlipped ? host.bounds.height - picked.maxY : picked.minY, width: picked.width, height: picked.height)
            if let image = bar.image(forSegment: bar.selectedSegment) {
                let white = NSImage(size: image.size, flipped: false) { rect in
                    image.draw(in: rect); NSColor.white.set(); rect.fill(using: .sourceIn); return true
                }
                white.draw(in: CGRect(x: place.midX - image.size.width / 2, y: place.midY - image.size.height / 2, width: image.size.width, height: image.size.height))
            } else if let label = bar.label(forSegment: bar.selectedSegment), !label.isEmpty {
                let text = NSAttributedString(string: label, attributes: [.font: bar.font ?? .systemFont(ofSize: 11), .foregroundColor: NSColor.white])
                let size = text.size()
                text.draw(at: CGPoint(x: place.midX - size.width / 2, y: place.midY - size.height / 2))
            }
        }
    }

    /// Customize with a part picked, for the page's part about it.
    /// A call and a recording, as the rows show them.
    static let goingOn = [
        LiveItem(id: "meeting", kind: .agent, symbol: "video.fill", color: Color(red: 0.35, green: 0.62, blue: 1), title: "Design Review", text: "in 5 min · 9:46–10:31 · Zoom", isClosable: true),
        LiveItem(id: "recording", kind: .agent, symbol: "record.circle", color: RecordingStyle.red, title: "Recording the screen", text: "12:04", since: nil),
    ]

    @Test func customize() async throws {
        let folder = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["NI_SCENES"]))
        let model = AppModel()
        for (name, kind, size, part) in [("customize-button", IslandWidgetKind.nowPlaying, (7, 3), ElementID.playbackButtons), ("customize-text", .nowPlaying, (7, 3), .trackInfo)] {
            var widget = IslandWidget(kind: kind, frame: GridRect(column: 0, row: 0, width: size.0, height: size.1), options: kind.defaultOptions)
            widget.sanitize()
            model.editedWidgets.replace(with: WidgetBoard(widgets: [widget]))
            model.media.injectDemo(Self.song, playing: true)
            try await Task.sleep(for: .seconds(0.6))
            let editing = ElementEditing()
            let first = CustomizeHost.window(widget.id, model: model, editing: editing, height: 660)
            let host = try #require(first.contentView)
            first.contentView = nil
            let window = SharpWindow(contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: host.frame.size), styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: .darkAqua)
            window.contentView = host
            try await Task.sleep(for: .seconds(0.4))
            editing.selected = part
            try await Task.sleep(for: .seconds(1))
            host.layoutSubtreeIfNeeded()
            let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(host.bounds.width * 3), pixelsHigh: Int(host.bounds.height * 3), bitsPerSample: 8,
                                                    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            rep.size = host.bounds.size
            host.cacheDisplay(in: host.bounds, to: rep)
            Self.pickedSegments(of: host, into: rep)
            try WidgetSnapshotTests.png(try #require(rep.cgImage)).write(to: folder.appending(path: "\(name).png"))
            window.contentView = nil
            window.close()
        }
    }

    static func shoot(_ scene: Scene, to folder: URL) async throws {
        let suite = "SiteScenes.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = Preferences(defaults: defaults)
        preferences.glassStyle = .black
        preferences.scale = .standard
        preferences.panel = scene.panel
        preferences.theme = scene.theme
        defer { preferences.theme = .default }
        // Search by what is typed only: no files, windows, shortcuts or people of this Mac.
        preferences.siri.searchDelay = 0
        preferences.siri.showsFiles = false
        preferences.siri.showsWindows = false
        preferences.siri.showsActions = false
        preferences.siri.showsPeople = false
        let model = AppModel(preferences: preferences)
        defer { model.assistant.end(); model.recorder.demo(false) }
        scene.prepare(model)
        model.island.apply(scene.presentation, animation: nil)
        let canvas = CGSize(width: 1000, height: 700)
        let root = IslandRootView()
            .environment(model)
            .environment(\.isWidgetSample, !scene.isLive)
            // As in the gallery: nothing of this Mac is read.
            .environment(\.isWidgetPreview, true)
            .environment(\.widgetDate, SitePictures.date)
            .environment(\.locale, Locale(identifier: "en_GB@hours=h23"))
            .environment(\.timeZone, TimeZone(identifier: "Europe/Budapest")!)
            .environment(\.colorScheme, .dark)
            .frame(width: canvas.width, height: canvas.height)
        let host = NSHostingView(rootView: root)
        let window = SharpWindow(contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: canvas), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = host
        host.frame = CGRect(origin: .zero, size: canvas)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .seconds(scene.wait))
        // As tall as what it found, as the controller sizes it.
        if case .assistant = scene.presentation {
            let room = model.assistant.room
            model.island.apply(.assistant(room), animation: nil)
            try await Task.sleep(for: .seconds(0.6))
            // The caret after the text, as typed.
            for field in fields(in: host) { field.currentEditor()?.selectedRange = NSRange(location: field.stringValue.utf16.count, length: 0) }
        } else if case .expanded(let page) = scene.presentation {
            model.island.page = page
            model.island.apply(scene.presentation, animation: nil)
            try await Task.sleep(for: .seconds(0.6))
        }
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
        let size = model.layout.size(for: model.island.presentation)
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(canvas.width * 4), pixelsHigh: Int(canvas.height * 4), bitsPerSample: 8,
                                                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = canvas
        if scene.isLayers, let context = NSGraphicsContext(bitmapImageRep: rep)?.cgContext {
            if host.layer?.isGeometryFlipped == true { context.translateBy(x: 0, y: canvas.height); context.scaleBy(x: 1, y: -1) }
            host.layer?.render(in: context)
        } else {
            host.cacheDisplay(in: host.bounds, to: rep)
        }
        pickedSegments(of: host, into: rep)
        // The island and its shoulders, nothing round them.
        let margin: CGFloat = 24
        let crop = CGRect(x: ((canvas.width - size.width) / 2 - margin) * 4, y: 0, width: (size.width + margin * 2) * 4, height: (size.height + 4) * 4).integral
        let image = try #require(rep.cgImage?.cropping(to: crop))
        try WidgetSnapshotTests.png(image).write(to: folder.appending(path: "\(scene.name).png"))
        print("scene \(scene.name) \(Int(size.width))x\(Int(size.height)) \(model.island.presentation)")
        window.contentView = nil
        window.close()
    }
}
