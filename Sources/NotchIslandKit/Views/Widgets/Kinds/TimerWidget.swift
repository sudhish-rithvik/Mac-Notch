import SwiftUI

/// The timer: a scale scrolled (or dragged) to the length, like the iPhone's Dynamic Island timer, over a row of its buttons
/// and the time in large orange digits (`TimerLayout`). While it counts, the ruler shows the minutes left and cannot be moved.
/// Its action (Start, Pause or Resume, Done) is always there; Cancel while it counts.
struct TimerWidget: View {
    let widget: IslandWidget
    let room: WidgetRoom

    @Environment(AppModel.self) private var model
    /// The pointer is over the widget: the ruler's scroll view is made ready (`TimerRuler.isAwake`).
    @State private var isPointerOver = false

    /// Orange, like the iPhone's timer.
    static let tint = Color.orange

    /// Its action's name and symbol as it stands.
    static func action(_ countdown: CountdownState) -> (title: String, symbol: String) {
        switch countdown {
        case .idle: (String(localized: "Start"), "play.fill")
        case .running: (String(localized: "Pause"), "pause.fill")
        case .paused: (String(localized: "Resume"), "play.fill")
        case .finished: (String(localized: "Done"), "checkmark")
        }
    }

    /// The minutes left, rounded up (the ruler while it counts).
    static func minutesLeft(_ state: CountdownState, at date: Date) -> Int {
        Int(((state.remaining(at: date) ?? 0) / 60).rounded(.up))
    }

    var body: some View {
        let countdown = model.timers.countdown, isCounting = countdown.isRunning || countdown.isPaused
        WidgetCanvas(widget: widget, room: isCounting ? room : room.hiding([.timerCancel])) { part in
            switch part.id {
            case .ruler: TimerRulerPart(isAwake: isPointerOver)
            case .readout: TimerReadout(part: part)
            case .timerActions: action(part)
            default:
                WidgetButton(part: part, symbol: "xmark", title: String(localized: "Cancel")) { model.timers.cancel() }
                    .transition(.opacity)
            }
        }
        .onHover { over in if over != isPointerOver { isPointerOver = over } }
        .animation(Motion.content, value: countdown)
    }

    private func action(_ part: PlacedPart) -> some View {
        let timers = model.timers, countdown = timers.countdown, action = Self.action(countdown)
        return WidgetButton(part: part, symbol: action.symbol, title: action.title, role: .main, tint: Self.tint) {
            switch countdown {
            case .idle: timers.start(duration: TimeInterval(TimerDraft.minutes(timers.draftDuration) * 60))
            case .running: timers.pause()
            case .paused: timers.resume()
            case .finished:
                timers.acknowledge()
                model.banners.dismiss(.timerFinished)
            }
        }
    }
}

/// The time: the length being set (following the ruler exactly, unanimated: a cross-fade per tick smeared the digits), or
/// what is left, dimmed while paused. A view of its own: it alone follows the length being set (the widget's body does not
/// read it).
private struct TimerReadout: View {
    let part: PlacedPart

    @Environment(AppModel.self) private var model

    var body: some View {
        let timers = model.timers, countdown = timers.countdown
        if countdown == .idle {
            WidgetText(part: part, text: IslandFormat.minutesClock(TimeInterval(TimerDraft.minutes(timers.draftDuration) * 60)), tint: TimerWidget.tint)
                .transaction { $0.animation = nil }
        } else {
            TickingValue(countdown: countdown) { seconds in
                WidgetText(part: part, text: IslandFormat.minutesClock(seconds), tint: TimerWidget.tint.opacity(countdown.isPaused ? 0.55 : 1))
            }
        }
    }
}

/// The ruler: set the length while idle, the minutes left while it counts.
private struct TimerRulerPart: View {
    let isAwake: Bool

    @Environment(AppModel.self) private var model

    var body: some View {
        let timers = model.timers
        switch timers.countdown {
        case .idle:
            TimerRuler(
                // A tick felt for every change made here (not read by this body: the length changes
                // at every tick of a swipe, and the body then built the ruler again each time).
                minutes: Binding(get: { TimerDraft.minutes(timers.draftDuration) },
                                 set: {
                                     let old = timers.draftDuration
                                     timers.draftDuration = TimeInterval(TimerDraft.minutes(TimeInterval($0 * 60)) * 60)
                                     if timers.draftDuration != old { model.haptics.play(.tick) }
                                 }),
                onInteraction: { model.island.isInteracting = $0 },
                isAwake: isAwake)
        case .running(let endDate, _):
            // Read again once a minute, on the countdown's own minute boundaries.
            let remaining = max(0, endDate.timeIntervalSinceNow), boundary = endDate.addingTimeInterval(-60 * (remaining / 60).rounded(.up))
            PanelTimelineView(.periodic(from: boundary, by: 60)) { context in
                TimerRuler(minutes: .constant(TimerWidget.minutesLeft(timers.countdown, at: context.date)), isEditable: false)
            }
        default:
            TimerRuler(minutes: .constant(TimerWidget.minutesLeft(timers.countdown, at: .now)), isEditable: false)
        }
    }
}
