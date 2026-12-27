import SwiftUI

/// A text inside a drawing — a time under the playback line, a value in a dial, the unit beside the ruler's marker: a
/// `WidgetText` at the place its drawing gives it (`PlacedPart.innerText`), from the drawing's top-leading corner. It takes
/// no room of the drawing, and no clicks from it.
struct InnerText: View {
    let part: PlacedPart
    let text: String
    /// Shorter wordings of it (`WidgetText.shorter`).
    var shorter: [String] = []
    /// The drawing's colour, for a text in it (`TextSlot.Tone.accent`).
    var tint: Color?

    var body: some View {
        WidgetText(part: part, text: text, shorter: shorter, tint: tint)
            .offset(x: part.frame.minX, y: part.frame.minY)
            .frame(width: 0, height: 0, alignment: .topLeading)
            .allowsHitTesting(false)
    }
}

nonisolated extension PlacedPart {
    /// A drawing's text as a part of its own.
    static func innerText(_ id: ElementID, _ frame: CGRect, _ slot: TextSlot) -> PlacedPart {
        let room = CGSize(width: frame.width, height: max(frame.height, LayoutKit.band(slot.size, lines: slot.lines)))
        return PlacedPart(id: id, slot: .text(id, frame, slot), frame: WidgetPlacement.boxFrame(room, slot: frame, text: slot))
    }
}
