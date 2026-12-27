import SwiftUI

/// The playback line over the track, with elapsed and remaining time under its two ends.
///
/// Progress is derived from `PlaybackClock` (an anchor, no ticker). While playing, the times are
/// `TickingValue`s (once a second, while on screen) and the line is moved by Core Animation
/// (`PlayedLine`), so nothing in SwiftUI changes between two seconds. While dragging, the slider
/// follows a local value and the seek is sent once, on release.
struct PlaybackScrubber: View {
    let clock: PlaybackClock?
    let duration: TimeInterval?
    let isPlaying: Bool
    /// Which song it is: a drag of one's line is never sent to the next.
    let track: String

    @Environment(AppModel.self) private var model
    @Environment(\.controlSize) private var controlSize
    @State private var livePosition: TimeInterval = 0
    @State private var dragPosition: TimeInterval?

    /// The times' size, which keeps its proportion to the line's thickness.
    private var points: CGFloat { controlSize >= .large ? 11 : 10 }

    var body: some View {
        GeometryReader { proxy in content(proxy.size) }
            // The song ended under the pointer: what was dragged was a place in that one. Held still and let go of, it
            // was sent to the new one; moved on, it is a drag of the new one's line.
            .onChange(of: track) { dragPosition = nil }
    }

    @ViewBuilder private func content(_ size: CGSize) -> some View {
        if let duration, duration > 0 {
            let shown = min(max(dragPosition ?? livePosition, 0), duration)
            let running = runningAnchor(duration: duration)
            let places = ScrubberPlaces(height: size.height, line: ScrubTrack.thickness(controlSize), points: points)
            // The line across the whole width (thick, thicker under the pointer, like Music's),
            // the times under its two ends.
            ScrubTrack(position: shown, duration: duration, startedAt: running?.start) { target in
                if dragPosition == nil { model.island.isInteracting = true }
                dragPosition = target
            } commit: {
                model.island.isInteracting = false
                guard let target = dragPosition else { return }
                livePosition = target
                dragPosition = nil
                model.media.send(.seek(target))
            }
            .offset(y: places.line - size.height / 2)
            .frame(height: size.height)
            .overlay(alignment: .topLeading) {
                time(isElapsed: true, width: size.width, top: places.times, of: duration, anchor: running?.start, still: shown)
                time(isElapsed: false, width: size.width, top: places.times, of: duration, anchor: running?.end, still: duration - shown)
            }
            .onChange(of: clock, initial: true) { livePosition = position(at: .now) }
            // Gone in the middle of a drag (a station came on), the line is never let go of: the next one would stand there.
            .onDisappear { dragPosition = nil }
        } else {
            // No length to go along (a station): set as the times are, where the line would start.
            Label("Live", systemImage: "dot.radiowaves.left.and.right")
                .labelIconToTitleSpacing(4)
                .font(.system(size: points, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: size.width, height: size.height, alignment: .leading)
        }
    }

    /// A time under its end of the line, `width` long: in half of it, from the figures' top. It counts from (or to) `anchor`, or stands at `still`; both are sized for the
    /// longest either comes to read (all of `duration` remaining), so they are alike and stay as they are.
    private func time(isElapsed: Bool, width: CGFloat, top: CGFloat, of duration: TimeInterval, anchor: Date?, still: TimeInterval) -> some View {
        let half = max((width - LayoutKit.gap) / 2, 1), band = LayoutKit.band(points)
        var slot = TextSlot.caption(points, alignment: isElapsed ? .leading : .trailing)
        slot.vertical = .top
        slot.least = 6
        slot.hasEvenDigits = true
        slot.widest = "-" + IslandFormat.clock(duration)
        let placed = PlacedPart.innerText(isElapsed ? .elapsedTime : .remainingTime,
                                          CGRect(x: isElapsed ? 0 : width - half, y: top, width: half, height: band), slot)
        return TickingValue(anchor: anchor, countsDown: !isElapsed, still: still) { seconds in
            InnerText(part: placed, text: (isElapsed ? "" : "-") + IslandFormat.clock(seconds))
        }
    }

    /// Start and end of the track on the wall clock while it plays at normal speed and is not being
    /// dragged: what the running times count from and to. nil otherwise (static text).
    private func runningAnchor(duration: TimeInterval) -> (start: Date, end: Date)? {
        guard isPlaying, dragPosition == nil, let clock, abs(clock.rate - 1) < 0.001 else { return nil }
        let start = clock.at.addingTimeInterval(-clock.elapsed)
        let end = start.addingTimeInterval(duration)
        guard end > .now else { return nil }
        return (start, end)
    }

    private func position(at date: Date) -> TimeInterval {
        clock?.position(at: date) ?? 0
    }
}

/// Where the playback line and the times under it are, in a room `height` tall: as far apart as leaves a little room
/// round the two, within limits.
nonisolated struct ScrubberPlaces {
    /// The line's middle, and the top of the times' figures.
    let line: CGFloat
    let times: CGFloat

    init(height: CGFloat, line thickness: CGFloat = 6, points: CGFloat = 10) {
        let band = LayoutKit.band(points), round: CGFloat = 7
        let gap = min(max(height - thickness - band - round, 4), 11)
        let top = (height - thickness - gap - band) * 4 / round
        line = top + thickness / 2
        times = top + thickness + gap
    }
}

/// The playback line: a thick capsule filled to the position, thicker while the pointer is on it
/// or dragging; a click or drag anywhere on it seeks (sent once, on release).
struct ScrubTrack: View {
    let position: TimeInterval
    let duration: TimeInterval
    /// While it plays on its own, when the track began by the wall clock: the line and its times count from this one moment
    /// (nil: the line stands at `position`).
    var startedAt: Date?
    let scrub: (TimeInterval) -> Void
    let commit: () -> Void

    @State private var isHovering = false
    @State private var isDragging = false
    @Environment(\.controlSize) private var controlSize
    @Environment(AppModel.self) private var model

    static func thickness(_ size: ControlSize) -> CGFloat { size >= .large ? 7 : 6 }

    var body: some View {
        let rest = Self.thickness(controlSize), height = isHovering || isDragging ? rest + 4 : rest
        // In the cover's colour.
        let fill = model.media.coverColor.map { Color($0) } ?? .white
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: height / 2, style: .continuous).fill(.white.opacity(0.22))
                PlayedLine(fraction: duration > 0 ? min(max(position / duration, 0), 1) : 0, startedAt: duration > 0 ? startedAt : nil,
                           duration: duration, opacity: isDragging ? 1 : 0.9, color: NSColor(fill).cgColor)
            }
            .frame(height: height)
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if !isDragging { SliderTicks.began() }
                        isDragging = true
                        let x = min(max(value.location.x / max(proxy.size.width, 1), 0), 1)
                        // Every percent of the track, settled and clicked as every slider's
                        // (`SliderTicks.settle`), from where the line is now: `position` is where it was when the
                        // clock last changed, and a click there (a song's start, the last place sought) did nothing.
                        let now = duration > 0 ? min(max(current / duration, 0), 1) : 0
                        if let settled = SliderTicks.settle(from: now, to: x, in: 0...1) {
                            scrub(duration * settled)
                        }
                    }
                    .onEnded { _ in
                        isDragging = false
                        commit()
                    }
            )
        }
        .frame(height: rest + 8)
        .onHover { isHovering = $0 }
        .animation(.spring(duration: 0.25, bounce: 0.2), value: isHovering || isDragging)
        .accessibilityElement()
        .accessibilityLabel("Playback Position")
        .accessibilityValue(Text(IslandFormat.clock(current)))
        .accessibilityAdjustableAction { direction in
            let step = max(5, duration / 50)
            switch direction {
            case .increment: scrub(min(current + step, duration)); commit()
            case .decrement: scrub(max(current - step, 0)); commit()
            @unknown default: break
            }
        }
    }

    /// Where it is at this moment.
    private var current: TimeInterval { startedAt.map { min(max(Date.now.timeIntervalSince($0), 0), duration) } ?? position }
}

/// The played part of the line, as a Core Animation layer: while the track plays, one animation
/// steps it to the end twice a second, drawn by the window server. A SwiftUI position ticking
/// once a second re-rendered the card, and every re-render set the island's interactive glass
/// springing for a third of a second (measured: ~40 frames a second while the panel was open).
struct PlayedLine: NSViewRepresentable {
    /// 0…1 while it stands.
    let fraction: Double
    /// While it plays: when the track began, and how long it is.
    let startedAt: Date?
    let duration: TimeInterval
    let opacity: Double
    let color: CGColor

    /// In the kept, hidden panel the line waits: its animation had the window server update it
    /// twice a second for as long as the panel was kept, unseen.
    @Environment(\.panelHiding) private var panelHiding
    private var isHidden: Bool { panelHiding?.isHidden == true }
    /// So does it on a page of the panel kept while another one is shown.
    @Environment(\.panelPageShown) private var pageShown

    func makeNSView(context: Context) -> PlayedLineView { PlayedLineView() }

    func updateNSView(_ view: PlayedLineView, context: Context) {
        view.color = color
        view.update(fraction: fraction, startedAt: startedAt, duration: duration, opacity: opacity, isPaused: isHidden || pageShown?.isShown == false)
    }
}

final class PlayedLineView: NSView {
    private let fill = CALayer()
    var color = NSColor.white.cgColor { didSet { fill.backgroundColor = color } }
    private var fraction = 0.0
    /// The moment the times count from too. A position taken when it was set and dated when it was drawn put the line behind
    /// them: by all that had played since the last seek, as soon as the player told the track's length more exactly.
    private var startedAt: Date?
    private var duration: TimeInterval = 0
    /// Hidden: the line stands where it is, and runs on from where the time puts it when shown.
    private var isPaused = false
    /// About one point of travel per step on a ~200-pt line for a three-minute track.
    nonisolated static let step: CFTimeInterval = 0.5
    /// Steps per animation at most (keyframes the render server holds).
    nonisolated static let maximumSteps = 2400
    nonisolated static let animationKey = "played"

    override init(frame: CGRect) {
        super.init(frame: frame)
        wantsLayer = true
        fill.anchorPoint = CGPoint(x: 0, y: 0.5)
        fill.backgroundColor = color
        layer?.addSublayer(fill)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { true }

    /// Clicks and drags belong to the SwiftUI track around it.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func update(fraction: Double, startedAt: Date?, duration: TimeInterval, opacity: Double, isPaused: Bool) {
        fill.opacity = Float(opacity)
        let moved = startedAt == nil ? fraction != self.fraction : duration != self.duration
        guard moved || startedAt != self.startedAt || isPaused != self.isPaused else { return }
        (self.fraction, self.startedAt, self.duration, self.isPaused) = (fraction, startedAt, duration, isPaused)
        restart()
    }

    override func layout() {
        super.layout()
        restart()
    }

    /// The part played at this moment.
    var playedNow: Double { startedAt.map { min(max(Date.now.timeIntervalSince($0) / duration, 0), 1) } ?? fraction }

    /// Where the line is now, and — while playing — one animation from there to the end.
    private func restart() {
        let width = bounds.width
        let height = bounds.height
        let now = playedNow, rate = startedAt == nil ? 0 : 1 / duration
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fill.removeAnimation(forKey: Self.animationKey)
        fill.cornerRadius = height / 2
        fill.position = CGPoint(x: 0, y: height / 2)
        fill.bounds = CGRect(x: 0, y: 0, width: Self.width(now, in: width, height: height), height: height)
        if rate > 0, now < 1, width > 0, !isPaused {
            // A step every half second (a longer one only on tracks over twenty minutes, where a
            // step is still a fraction of a point), as discrete keyframes: the render server draws a
            // frame only when the line steps. A linear animation with a 2 fps frame-rate hint was
            // drawn far more often (~200 window-server wake-ups a second, ~25–70 mW while the
            // panel was open on a playing track, measured), the hint notwithstanding.
            let duration = (1 - now) / rate
            let step = max(Self.step, duration / Double(Self.maximumSteps))
            let steps = max(1, Int((duration / step).rounded(.up)))
            let animation = CAKeyframeAnimation(keyPath: "bounds.size.width")
            animation.values = (0..<steps).map {
                NSNumber(value: Double(Self.width(min(now + rate * step * Double($0), 1), in: width, height: height)))
            }
            animation.keyTimes = (0...steps).map { NSNumber(value: min(step * Double($0) / duration, 1)) }
            animation.calculationMode = .discrete
            animation.duration = duration
            animation.fillMode = .forwards
            animation.isRemovedOnCompletion = false
            fill.bounds.size.width = Self.width(1, in: width, height: height)
            fill.add(animation, forKey: Self.animationKey)
        }
        CATransaction.commit()
    }

    /// A capsule never narrower than it is tall.
    nonisolated static func width(_ fraction: Double, in width: CGFloat, height: CGFloat) -> CGFloat {
        max(height, width * CGFloat(fraction))
    }
}
