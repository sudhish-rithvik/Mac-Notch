import SwiftUI

/// A text part of a widget, set in its room (`TextFit`): the largest letters that fit, standing where its alignment puts
/// them, up and down as well as across. Its lines are broken and placed here, not by `Text`: what is measured is what is
/// drawn.
struct WidgetText: View {
    let part: PlacedPart
    let text: String
    /// The widest it comes to read now, where its layout does not know it.
    var widest: String?
    /// Shorter wordings of it, from the longest: the first that fits at its full size, on the lines it is written in, is shown.
    var shorter: [String] = []
    /// The widget's colour, for a text in it (`TextSlot.Tone.accent`).
    var tint: Color?

    @Environment(AppModel.self) private var model: AppModel?

    var body: some View {
        let (part, text) = Self.shown(part, text, shorter: shorter, widest: widest)
        if let slot = part.text {
            let fitted = Self.fitted(part, text: text), font = TextFit.font(slot, points: fitted.points)
            let pieces = fitted.lines.enumerated().map { Piece(id: $0, line: $1) }
            PlacedLines(lines: fitted.lines, alignment: slot.alignment) {
                ForEach(pieces) { piece in line(piece.line, slot: slot, font: font, isLast: piece.id == pieces.count - 1) }
            }
            .frame(width: part.frame.width, height: part.frame.height, alignment: .topLeading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: text))
        }
    }

    /// The part with its widest reading, and the wording that fits it.
    private static func shown(_ part: PlacedPart, _ text: String, shorter: [String], widest: String?) -> (PlacedPart, String) {
        var part = part
        if let widest, var slot = part.text {
            slot.widest = widest
            part.slot.content = .text(slot)
        }
        guard !shorter.isEmpty, let slot = part.text else { return (part, text) }
        // On more lines than it is written in only where it shares its room.
        let wraps = slot.sharesRoom && !slot.hasEvenDigits, wordings = ([text] + shorter).filter { slot.lines > 1 || !$0.contains("\n") }
        /// The size `wording` is set at where it is whole and on its own lines.
        func points(_ wording: String) -> CGFloat {
            let fitted = fitted(part, text: wording)
            return !fitted.isCut && (wraps || fitted.lines.count == wording.split(separator: "\n").count) ? fitted.points : 0
        }
        return (part, wordings.first { points($0) >= slot.size * 0.88 } ?? wordings.last ?? text)
    }

    /// How a text part is set: its letters' size and lines in its room.
    static func fitted(_ part: PlacedPart, text: String) -> FittedText {
        guard let slot = part.text else { return FittedText(points: 0, lines: []) }
        return TextFit.fit(text, in: part.frame.size, slot: slot)
    }

    private struct Piece: Identifiable {
        var id: Int
        var line: FittedText.Line
    }

    private func line(_ line: FittedText.Line, slot: TextSlot, font: NSFont, isLast: Bool) -> some View {
        let color = color(slot.tone), units = !line.isCut && (isLast || slot.hasSmallUnits) ? slot.units(in: line.text) : []
        return content(line.text, color: color, units: units, unitFont: units.isEmpty ? nil : TextFit.unitFont(slot, points: font.pointSize))
            .font(Font(font))
            .foregroundStyle(color)
            .lineLimit(1)
            .truncationMode(.tail)
            .fixedSize(horizontal: !line.isCut, vertical: true)
    }

    private func content(_ line: String, color: AnyShapeStyle, units: [Range<String.Index>], unitFont: NSFont?) -> Text {
        guard let unitFont else { return Text(verbatim: line) }
        var text = Text(verbatim: ""), end = line.startIndex
        for range in units {
            let unit = Text(verbatim: String(line[range])).font(Font(unitFont)).foregroundStyle(color.opacity(0.6))
            text = Text("\(text)\(Text(verbatim: String(line[end..<range.lowerBound])))\(unit)")
            end = range.upperBound
        }
        return Text("\(text)\(Text(verbatim: String(line[end...])))")
    }

    private func color(_ tone: TextSlot.Tone) -> AnyShapeStyle {
        switch tone {
        case .primary: AnyShapeStyle(.primary)
        case .secondary: AnyShapeStyle(.secondary)
        case .accent: tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.primary)
        case .cover: model?.media.coverColor.map { AnyShapeStyle(Color($0)) } ?? AnyShapeStyle(.primary)
        }
    }
}

/// Puts each line's text at its place: by its baseline, and by the edge its alignment holds.
private struct PlacedLines: Layout {
    let lines: [FittedText.Line]
    let alignment: TextStyle.Alignment

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: .zero)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (line, subview) in zip(lines, subviews) {
            let own = ProposedViewSize(width: line.isCut ? line.width : nil, height: nil)
            let size = subview.dimensions(in: own)
            let x: CGFloat = switch alignment {
            case .leading: line.x
            case .center: line.x + (line.width - size.width) / 2
            case .trailing: line.x + line.width - size.width
            }
            let place = CGPoint(x: bounds.minX + x, y: bounds.minY + line.baseline - size[VerticalAlignment.firstTextBaseline])
            // (In no room at all a line has no place, and SwiftUI stops the app at one that is not a number.)
            subview.place(at: place.x.isFinite && place.y.isFinite ? place : bounds.origin, anchor: .topLeading, proposal: own)
        }
    }

    // Nothing lines up with its lines: asked, SwiftUI would place (and measure) them all once more.
    func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews,
                           cache: inout ()) -> CGFloat? { nil }
    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews,
                           cache: inout ()) -> CGFloat? { nil }
}
