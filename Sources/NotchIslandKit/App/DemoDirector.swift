import AppKit
import SwiftUI

/// Runs `notchisland://demo/…`: injects fake state so every island presentation can be shown and
/// screenshotted on demand, and takes all of it back out on `demo/reset`.
///
/// It remembers exactly what it injected (shelf items it added, the countdown it started) so a reset restores the real state without touching anything
/// the user did in between.
@MainActor final class DemoDirector {
    /// How long the fake drag of `demo/drop` stays "in flight".
    static let dropDuration: Duration = .seconds(4)
    /// `demo/timerdone` starts a countdown this short and lets it finish for real.
    static let timerDuration: TimeInterval = 3

    /// Read-only system images: they exist on every Mac and, unlike `~/Desktop`, reading them
    /// triggers no privacy prompt.
    private static let picturesDirectory = URL(fileURLWithPath: "/System/Library/Desktop Pictures", isDirectory: true)

    private var dropTask: Task<Void, Never>?
    private var isDropActive = false
    private var demoCountdown: CountdownState?
    private var demoShelfIDs: Set<ShelfItem.ID> = []

    func run(_ command: DemoCommand, model: AppModel) {
        switch command {
        case .media:
            model.media.injectDemo(Self.demoTrack(), playing: true)
        case .charging:
            model.power.injectDemo(.demo(level: 76, charging: true, minutes: 72), event: .connected)
        case .unplug:
            model.power.injectDemo(.demo(level: 76, charging: false, minutes: 312), event: .disconnected)
        case .low:
            model.power.injectDemo(.demo(level: 9, charging: false, minutes: 38), event: .low(threshold: 10))
        case .timerDone:
            model.timers.start(duration: Self.timerDuration)
            demoCountdown = model.timers.countdown
        case .drop:
            beginDrop(model)
        case .shelf:
            addShelfSamples(model)
        case .shelfPreview(let index):
            let items = model.shelf.items
            let id = index.flatMap { items.indices.contains($0) ? items[$0].id : nil }
            if id != nil { model.controller.expand(page: .shelf, pinned: false, userInitiated: true) }
            withAnimation(.spring(duration: 0.38, bounce: 0.12)) { model.shelf.preview = id }
        case .pageSwipe(let next, let turns):
            model.controller.simulatePageSwipe(next: next, turns: turns)
        case .reset:
            reset(model)
        case .hover(let inside):
            model.controller.simulatePointer(inside: inside)
        case .power(let onBattery):
            model.power.followSource(demo: onBattery)
        case .away(let away):
            model.simulateAway(away)
        case .airPods:
            model.airPodsConnected(.demo)
        case .displays:
            model.showDisplaysNotice()
        case .agent(let demo): model.agents.demo(demo)
        case .track(let title):
            var track = Self.pictureTrack()
            track.title = title
            model.media.injectDemo(track, playing: true)
        case .lastPlayed(let on):
            let sample = Self.pictureTrack()
            model.media.injectDemoLastPlayed(on ? LastPlayedTrack(title: sample.title, artist: sample.artist, album: sample.album) : nil,
                                             artwork: on ? sample.artworkData : nil)
        case .quiet(let on):
            model.demoQuietsMedia = on
        case .airPodsMode(let mode):
            model.airPodsModeChanged(name: AirPodsInfo.demo.name, to: mode)
        case .surface(let style):
            withAnimation(.spring(duration: 0.25)) { model.preferences.glassStyle = style }
        case .freeze(let time):
            LeanSpring.frozenTime = time
        case .openCurve(let curve):
            if curve == .standard { UserDefaults.standard.removeObject(forKey: OpenCurve.key) }
            else { UserDefaults.standard.set(curve.rawValue, forKey: OpenCurve.key) }
        case .anchorTarget(let on):
            model.anchor.demoTarget(on)
        case .recording(let on):
            model.recorder.demo(on)
        case .voice(let text, let listening): model.voice.demo(text, listening: listening)
        case .recordingThumbnail:
            // The last movie this run, else the newest "Screen Recording …" where they are saved.
            let folder = ScreenRecorder.saveDirectory()
            let newest = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey]))?
                .filter { $0.lastPathComponent.hasPrefix("Screen Recording") && $0.pathExtension == "mov" }
                .max { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }
            if let url = model.recorder.lastMovie ?? newest {
                model.recordingThumbnail.show(url, display: model.metrics?.displayID)
            }
        }
    }

    /// Called when the app stops: nothing may fire into a stopped model.
    func cancel() {
        dropTask?.cancel()
        dropTask = nil
    }

    /// Only the demo's own: a timer of the user's goes on.
    private func endDemoCountdown(_ model: AppModel) {
        if let demoCountdown, model.timers.countdown == demoCountdown { model.timers.cancel() }
        demoCountdown = nil
    }

    /// Now Playing's picture: a made-up track, its cover drawn here (nothing of the system's).
    private static func pictureTrack() -> NowPlayingItem {
        var song = SampleSong.item
        song.artworkData = SampleSong.cover.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:]) }
        return song
    }

    private func beginDrop(_ model: AppModel) {
        dropTask?.cancel()
        if !isDropActive {
            isDropActive = true
            model.controller.externalDragBegan()
        }
        dropTask = Task { [weak self, weak model] in
            do { try await Task.sleep(for: Self.dropDuration) } catch { return }
            guard let self, let model else { return }
            self.endDrop(model)
        }
    }

    private func endDrop(_ model: AppModel) {
        dropTask = nil
        guard isDropActive else { return }
        isDropActive = false
        model.controller.externalDragEnded()
    }

    private func addShelfSamples(_ model: AppModel) {
        let before = Set(model.shelf.items.map(\.id))
        model.shelf.add(Self.sampleFiles())
        // Only items that were not on the shelf already belong to the demo (add() de-duplicates).
        demoShelfIDs.formUnion(model.shelf.items.map(\.id).filter { !before.contains($0) })
        model.controller.expand(page: .shelf, pinned: false, userInitiated: true)
    }

    private func reset(_ model: AppModel) {
        dropTask?.cancel()
        endDrop(model)
        model.media.injectDemo(nil, playing: false)
        model.power.injectDemo(nil, event: nil)
        model.recorder.demo(false)
        model.agents.demo(nil)
        endDemoCountdown(model)
        if case .finished = model.timers.countdown {
            model.timers.acknowledge()
        }
        for id in demoShelfIDs {
            model.shelf.remove(id)
        }
        demoShelfIDs.removeAll()
        model.banners.dismiss()
        model.controller.collapse()
    }

    /// A made-up track whose artwork is one of the square desktop-picture thumbnails (356 px HEIC,
    /// ~30 KB — the size real album art arrives in).
    private static func demoTrack() -> NowPlayingItem {
        let thumbnails = picturesDirectory.appending(path: ".thumbnails", directoryHint: .isDirectory)
        let artwork = images(in: thumbnails).first.flatMap { try? Data(contentsOf: $0) }
        return NowPlayingItem(
            title: "Island Lights",
            artist: "The Notches",
            album: "Liquid Glass",
            duration: 214,
            artworkData: artwork,
            bundleIdentifier: "com.apple.Music"
        )
    }

    private static func sampleFiles() -> [URL] {
        Array(images(in: picturesDirectory).prefix(4))
    }

    private static func images(in directory: URL) -> [URL] {
        let contents = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        return contents
            .filter { $0.pathExtension.lowercased() == "heic" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}

private extension PowerState {
    static func demo(level: Int, charging: Bool, minutes: Int) -> PowerState {
        PowerState(
            hasBattery: true,
            level: level,
            isCharging: charging,
            isPluggedIn: charging,
            isCharged: false,
            minutesRemaining: minutes,
            isLowPowerMode: false
        )
    }
}

private extension URL {
    var creationDate: Date? { (try? resourceValues(forKeys: [.creationDateKey]))?.creationDate }
}
