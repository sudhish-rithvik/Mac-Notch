import SwiftUI

/// The battery with its percentage cut out of it, and the time left (`BatteryLayout`).
struct BatteryWidget: View {
    let widget: IslandWidget
    let room: WidgetRoom

    @Environment(AppModel.self) private var model

    /// "Charging"; on power, "Charged" (or "On Hold" while charging waits); "3h 12m left", or "Calculating" while the system
    /// estimates (the first minutes off the charger), as macOS says it. Nil only without a battery.
    /// `short`: without "left" ("3h 12m"), where the whole does not fit.
    static func remaining(_ state: PowerState, short: Bool = false) -> String? {
        if state.isCharging { return String(localized: "Charging") }
        if state.isPluggedIn { return state.isCharged ? String(localized: "Charged") : String(localized: "On Hold") }
        guard state.hasBattery else { return nil }
        guard let minutes = state.minutesRemaining, minutes > 0 else { return String(localized: "Calculating") }
        let text = Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
        return short ? text : String(localized: "\(text) left")
    }

    var body: some View {
        let state = model.power.state
        WidgetCanvas(widget: widget, room: room) { part in
            if part.id == .batteryGlyph {
                BatteryGlyph(level: state.level, isCharging: state.isCharging, isPluggedIn: state.isPluggedIn, tint: state.tint,
                             showsPercentage: true, height: min(part.frame.height, part.frame.width / 2.42))
            } else if let text = Self.remaining(state), let time = Self.remaining(state, short: true), let slot = part.text {
                Group {
                    if time.contains(where: \.isNumber) {
                        BatteryTimeFigure(part: part, slot: slot, time: time, rest: text.hasPrefix(time) ? String(text.dropFirst(time.count)) : "")
                    } else {
                        WidgetText(part: Self.asWord(part, slot), text: text)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: text))
            }
        }
    }

    private static func asWord(_ part: PlacedPart, _ slot: TextSlot) -> PlacedPart {
        var part = part
        part.slot.content = .text(BatteryLayout.word(slot))
        return part
    }
}

/// The time left as a figure, and after it, as small as its units, the word that says what it is: "3h 12m left". Without
/// that word where the longest time would have no room beside it.
private struct BatteryTimeFigure: View {
    let part: PlacedPart
    let slot: TextSlot
    let time: String
    /// " left": the rest of the wording, with the space before it.
    let rest: String

    var body: some View {
        let fitted = WidgetText.fitted(part, text: time), word = rest.trimmingCharacters(in: .whitespaces)
        let font = TextFit.unitFont(slot, points: fitted.points), wide = TextFit.width(of: word, font: font)
        let width = word.isEmpty ? 0 : TextFit.width(of: rest, font: font)
        let longest = WidgetText.fitted(part, text: "88h 88m").lines.map(\.width).max() ?? 0
        if width > 0, longest + width <= part.frame.width, fitted.lines.count == 1, let line = fitted.lines.first {
            let points = fitted.points * TextSlot.unitShare, band = LayoutKit.band(points)
            let small = TextSlot(size: points, weight: .medium, design: .rounded, vertical: .bottom)
            let room = CGRect(x: line.x + line.width - wide, y: line.baseline - band, width: wide + 1, height: band)
            ZStack(alignment: .topLeading) {
                // The figure makes way for the word at the row's end.
                WidgetText(part: part, text: time).offset(x: -width)
                InnerText(part: .innerText(part.id, room, small), text: word)
                    .opacity(0.6)
            }
        } else {
            WidgetText(part: part, text: time)
        }
    }
}
