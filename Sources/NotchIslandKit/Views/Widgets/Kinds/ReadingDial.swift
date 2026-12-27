import SwiftUI

/// A reading as a dial says it: the number and, smaller after it, its unit.
struct DialReading: Equatable {
    /// "2.45".
    var number: String
    /// "%"; "": none.
    var unit = ""
    /// The widest number it comes to show: set for it, so its size stays.
    var widest: String?

    /// The unit as it stands after the number: close to it.
    private var end: String { unit.isEmpty ? unit : "\u{200A}" + unit }
    var text: String { number + end }

    func slot(_ size: CGFloat) -> TextSlot {
        var slot = TextSlot.value(size, alignment: .center, widest: (widest ?? number) + end, unit: unit.isEmpty ? nil : end)
        slot.least = 6
        return slot
    }

    /// How large it is set in a dial's middle.
    func points(inDial diameter: CGFloat) -> CGFloat {
        let texts = DialTexts(diameter: diameter)
        return WidgetText.fitted(.innerText(.value, texts.value, slot(texts.valueSize)), text: text).points
    }
}

/// A word on a dial, over its value or under it.
struct DialWord {
    var text: String
    /// Said shorter where the whole does not fit.
    var shorter: [String] = []
    /// nil: dim, as the name.
    var tint: Color?
}

/// A dial: its arc, open at the bottom, in its colour with a bead at the fill's end, the word over the value, the value, a
/// line under it, and its name in the arc's opening (`DialTexts`).
struct ReadingDial: View {
    /// 0…1 along the arc; nil before the first reading (nothing filled).
    let fraction: Double?
    let diameter: CGFloat
    /// nil before the first reading.
    let reading: DialReading?
    /// "Light": over the value; nil: none.
    let word: DialWord?
    /// "CPU": in the arc's opening.
    let name: String
    /// "of 16 GB": a small line under the value; nil: none.
    var detail: DialWord?
    /// The value's size: dials side by side share one.
    let valueSize: CGFloat
    let tint: Color
    let accessibilityLabel: String

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let texts = DialTexts(diameter: diameter), reading = reading ?? DialReading(number: "—")
        ZStack(alignment: .topLeading) {
            RingLayers(fraction: fraction ?? 0, diameter: diameter, line: max(DialTexts.line(diameter), min(diameter * 0.1, 3)),
                       track: scheme == .light ? .black.opacity(0.12) : .white.opacity(0.08), fill: tint, minimumFill: fraction == nil ? 0 : 0.004)
            Group {
                InnerText(part: .innerText(.value, texts.value, reading.slot(valueSize)), text: reading.text)
                if let word { self.word(word, in: texts.word, size: texts.captionSize) }
                if let detail, let room = texts.detail { self.word(detail, in: room, size: texts.captionSize) }
                InnerText(part: .innerText(.label, texts.name, .caption(texts.captionSize, alignment: .center)), text: name)
            }
            // A new reading every two seconds: it just changes (a cross-fade smeared).
            .transaction { $0.animation = nil }
        }
        .frame(width: diameter, height: diameter)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityLabel))
        // The opening's foot is empty: the dial stands at the top of its frame.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func word(_ word: DialWord, in room: CGRect, size: CGFloat) -> InnerText {
        var slot = TextSlot.caption(size, alignment: .center)
        slot.least = 6.5
        if word.tint != nil { slot.tone = .accent }
        return InnerText(part: .innerText(.label, room, slot), text: word.text, shorter: word.shorter, tint: word.tint)
    }
}
