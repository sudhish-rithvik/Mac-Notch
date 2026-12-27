import SwiftUI

/// Dials in a row (System's loads).
///
/// A dial is a circle open at the bottom with its name in the opening, so what is seen of it is a
/// little lower than it is wide (`aspect`): it stands in the widget with the same room over it, under
/// it and at its sides and between them.
nonisolated enum DialRow {
    /// A dial's height, from the top of its arc to the foot of its name, to its width.
    static let aspect: CGFloat = 0.94
    /// Smaller than this a dial has no room for its value: it is left out.
    static let least: CGFloat = 48

    /// `count` dials as large as the widget holds them, spread over its width; none where they have no room.
    static func dials(_ count: Int, in room: WidgetRoom) -> [CGRect] {
        guard count > 0 else { return [] }
        let outer = room.outer, number = CGFloat(count)
        let full = min(room.height, outer.height * 0.883, room.width).rounded(.down)
        let widest = ((outer.width - (number + 1) * LayoutKit.closest) / number).rounded(.down), diameter = min(full, widest)
        guard diameter >= least else { return [] }
        let gap = (outer.width - number * diameter) / (number + 1), height = diameter * aspect
        return (0..<count).map { index in
            CGRect(x: gap - room.padding + CGFloat(index) * (diameter + gap), y: (room.height - height) / 2, width: diameter, height: height)
        }
    }

    /// The dial's own diameter in its frame.
    static func diameter(in size: CGSize) -> CGFloat { max(min(size.width, size.height / aspect), 1) }
}

/// Where a dial's texts are, in the square round its circle: the value in its middle, a word over it, a
/// line under it, its name in the arc's opening — each no wider than the circle is at its height, clear
/// of the arc. A small dial has no line under its value, and the others larger.
nonisolated struct DialTexts: Equatable, Sendable {
    var value: CGRect
    var name: CGRect
    var word: CGRect
    var detail: CGRect?
    /// The value's size, and the other texts'.
    var valueSize: CGFloat
    var captionSize: CGFloat
    /// From here a dial has all of its texts; under it all but the line under the value.
    static let full: CGFloat = 62

    /// The arc's line.
    static func line(_ diameter: CGFloat) -> CGFloat { max(diameter * 0.059, 2) }

    init(diameter: CGFloat) {
        let middle = diameter / 2, isFull = diameter >= Self.full
        // The circle letters keep in: the arc's inner edge, and a little off it.
        let inner = middle - Self.line(diameter) - max(diameter * 0.055, 3.5)
        // With a line under it the value is a little over the middle; without one a little under it, the word over it
        // as clear of the arc as it is of the name.
        let center = diameter * (isFull ? -0.02 : 0.03)
        /// A line of letters `band` tall, its middle `y` under the dial's, with `spare` round it to grow in.
        func room(_ y: CGFloat, band: CGFloat, spare: CGFloat = 0) -> CGRect {
            let reach = abs(y) + band / 2
            let width = 2 * max(inner * inner - reach * reach, 1).squareRoot()
            return CGRect(x: middle - width / 2, y: middle + y - band / 2 - spare, width: width, height: band + 2 * spare)
        }
        valueSize = isFull ? LayoutKit.points(diameter, 0.25, 14...32) : LayoutKit.points(diameter, 0.27, 9...16)
        captionSize = isFull ? LayoutKit.points(diameter, 0.13, 8.5...14) : LayoutKit.points(diameter, 0.16, 7.5...9)
        let band = LayoutKit.band(valueSize), small = LayoutKit.band(captionSize)
        value = room(center, band: band, spare: band * 0.25)
        let away = band / 2 + diameter * 0.075 + small / 2
        word = room(center - away, band: small, spare: 1)
        if isFull { detail = room(center + away, band: small, spare: 1) }
        // Between the arc's two ends, on the line they end on.
        let width = diameter * 0.52, foot = diameter * (DialRow.aspect - 0.012)
        name = CGRect(x: middle - width / 2, y: foot - small, width: width, height: small).insetBy(dx: 0, dy: -diameter * 0.03)
    }
}
