import SwiftUI

/// What a readout shows now: its value, what names it and its symbol.
struct WidgetReading: Equatable {
    var value: String
    /// The widest it may come to show: sized for it, so the type does not jump as the reading changes.
    var widest: String?
    var symbol: String
    /// What the value is, in fewer and fewer words: the first there is room for is shown.
    var captions: [String]
}

/// A readout, the base of every widget that shows one value: its symbol over a caption, and the value at the row's end
/// (`ReadingLayout`).
struct ReadingWidget: View {
    let widget: IslandWidget
    let room: WidgetRoom
    let reading: WidgetReading

    var body: some View {
        WidgetCanvas(widget: widget, room: room) { part in
            switch part.id {
            case .symbol:
                WidgetButton(part: part, symbol: reading.symbol, role: .symbol).offset(x: inkShift(part))
            case .label:
                caption(part)
            default:
                WidgetText(part: part, text: reading.value, widest: reading.widest)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(reading.captions.first ?? ""): \(reading.value)"))
    }

    /// The longest wording that is whole at its full size: the texts of all the readouts beside each other are as large.
    private func caption(_ part: PlacedPart) -> some View {
        var words = reading.captions
        if let slot = part.text, let first = words.firstIndex(where: { WidgetText.fitted(part, text: $0).points >= slot.size * 0.97 }) {
            words.removeFirst(first)
        }
        return WidgetText(part: part, text: words.first ?? "", shorter: Array(words.dropFirst()))
    }

    /// A symbol the kind has only at times (an exclamation mark): its ink starts where that of the usual one does.
    private func inkShift(_ part: PlacedPart) -> CGFloat {
        let usual = ReadingLayout.symbol(of: widget.kind)
        guard reading.symbol != usual else { return 0 }
        return WidgetButton.symbolFrame(usual, in: part).minX - WidgetButton.symbolFrame(reading.symbol, in: part).minX
    }
}
