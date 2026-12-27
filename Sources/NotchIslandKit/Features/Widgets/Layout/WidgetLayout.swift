import AppKit
import SwiftUI

/// The room a widget's parts are laid out in: its inside (less the padding round it), and what the
/// layout needs to know of the widget round it.
nonisolated struct WidgetRoom: Equatable, Sendable {
    /// The widget's inside, in points.
    var size: CGSize
    /// From the inside to the widget's edge.
    var padding: CGFloat = WidgetMetrics.padding
    /// The widget's own corners: parts in them are concentric with them.
    var corners: RectangleCornerRadii = .uniform(WidgetMetrics.cornerRadius)
    /// Parts that have nothing to show now (Cancel while no timer runs).
    var hidden: Set<ElementID> = []
    /// Buttons that say a word now instead of showing a symbol (Listen Again), by how wide it is.
    var words: [ElementID: CGFloat] = [:]
    /// The song Now Playing names, and what its title and artist need of their room (`SongTexts`); nil: laid out for any.
    var song: SongRoom?

    var width: CGFloat { size.width }
    var height: CGFloat { size.height }
    /// The widget with its padding.
    var outer: CGSize { CGSize(width: size.width + 2 * padding, height: size.height + 2 * padding) }
    /// That, from the inside's top-leading corner.
    var whole: CGRect { CGRect(origin: CGPoint(x: -padding, y: -padding), size: outer) }

    /// The inside of a widget `outer` large.
    init(outer: CGSize, padding: CGFloat = WidgetMetrics.padding, corners: RectangleCornerRadii = .uniform(WidgetMetrics.cornerRadius)) {
        size = CGSize(width: max(0, outer.width - 2 * padding), height: max(0, outer.height - 2 * padding))
        self.padding = padding
        self.corners = corners
    }

    func hiding(_ parts: Set<ElementID>) -> WidgetRoom {
        var room = self
        room.hidden.formUnion(parts)
        return room
    }
}

/// A song's title and artist in Now Playing's room.
nonisolated struct SongRoom: Equatable, Sendable {
    /// In the words that are shown (`SongTitle`).
    var title: String
    var artist: String
    /// How tall a box each of the two needs in the room they share, where it is not read in the ones every song has; nil: it is.
    var titleBox: CGFloat?
    var artistBox: CGFloat?
    /// The artist's letters are never larger: as large as the title's.
    var artistLimit: CGFloat?
}

/// Where a widget's layout puts one of its parts, and how it sets it. The layout is a function of the widget and its room
/// alone. It never goes by what a value reads now — nothing moves as that changes; what little it has to know (the words on
/// a button, how long a song's title is) its room says.
nonisolated struct WidgetSlot: Equatable, Sendable, Identifiable {
    var id: ElementID
    /// In the widget's inside, from its top-leading corner.
    var frame: CGRect
    var content: Content = .drawing
    /// The frame of a picture that reaches the widget's edges.
    var edges: CGRect?

    nonisolated enum Content: Equatable, Sendable {
        /// A part that draws itself in its frame: a line, a dial, a picture.
        case drawing
        case text(TextSlot)
        case button(ButtonSlot)
    }

    var text: TextSlot? { if case .text(let slot) = content { slot } else { nil } }
    var button: ButtonSlot? { if case .button(let slot) = content { slot } else { nil } }

    static func text(_ id: ElementID, _ frame: CGRect, _ slot: TextSlot) -> WidgetSlot {
        WidgetSlot(id: id, frame: frame, content: .text(slot))
    }

    static func button(_ id: ElementID, _ frame: CGRect, _ slot: ButtonSlot = ButtonSlot()) -> WidgetSlot {
        WidgetSlot(id: id, frame: frame, content: .button(slot))
    }

    static func drawing(_ id: ElementID, _ frame: CGRect) -> WidgetSlot { WidgetSlot(id: id, frame: frame) }
}

/// How a widget sets one of its texts.
///
/// Its frame is measured in letters, not in lines: the top of the frame is the top of the capitals,
/// its bottom the last baseline (what hangs under the baseline hangs under the frame). So two texts,
/// or a text and a button, line up by what is seen. (A box, `isBox`, is measured with all of its letters.)
nonisolated struct TextSlot: Equatable, Hashable, Sendable {
    /// As large as this where it fits, in points; a longer text as much smaller as it takes to be whole. One too long to be
    /// read whole is cut at `least`, about three quarters: smaller, it no longer goes with what is beside it.
    var size: CGFloat
    var least: CGFloat = 8
    var weight: NSFont.Weight = .regular
    var design: TextStyle.Design = .standard
    var alignment: TextStyle.Alignment = .leading
    var vertical: TextStyle.VerticalAlignment = .center
    /// At most this many lines: more than one only where it keeps the letters larger.
    var lines = 1
    /// Its frame is a box: the text is whole in it with what hangs under it. Else it is a line of the widget's.
    var isBox = false
    /// Its letters are never larger than this.
    var limit: CGFloat?
    /// It shares its room with another text by how long each is (a song's title and artist, `SongTexts`): it goes on as many
    /// lines as its box has room for.
    var sharesRoom = false
    var tone: Tone = .primary
    /// Figures all as wide, so a running number does not wobble.
    var hasEvenDigits = false
    /// The widest text it comes to show: sized for it, so the letters keep their size as it changes.
    var widest: String?
    /// What the text ends in where that is only its unit ("%", " GB"): set smaller and dimmer on its line, and
    /// counted half in what stands in the middle.
    var unit: String?
    /// So is every unit after a figure ("3d 4h", "9:41 PM"), whatever they are in the user's language.
    var hasSmallUnits = false

    /// A unit's size to its figure's.
    static let unitShare: CGFloat = 0.54

    /// The end of `text` that is its `unit`: on a line of its own, that without the space before it.
    static func unit(_ unit: String?, in text: String) -> String? {
        guard let unit, !text.hasSuffix(unit) else { return unit }
        let alone = unit.trimmingCharacters(in: .whitespaces)
        return text == alone ? alone : nil
    }

    /// The parts of `text` set as units: its `unit`, or each word right after a figure, with the space between them.
    func units(in text: String) -> [Range<String.Index>] {
        guard hasSmallUnits else {
            return Self.unit(unit, in: text).map { [text.index(text.endIndex, offsetBy: -$0.count)..<text.endIndex] } ?? []
        }
        return text.matches(of: /\d(\s?°?\p{L}+)/).map { $0.output.1.startIndex..<$0.output.1.endIndex }
    }

    /// The size a text set at `points` is cut at where it is too long to be whole.
    func least(at points: CGFloat) -> CGFloat { min(points, size) * min(least / size, 1) }

    /// On how many lines at most it goes.
    var mostLines: Int { isBox && sharesRoom ? .max : lines }

    nonisolated enum Tone: Hashable, Sendable {
        /// The widget's main text.
        case primary
        /// Its captions, dimmer.
        case secondary
        /// In the widget's own colour (the timer's orange).
        case accent
        /// In the colour of the song's cover.
        case cover
    }

    /// A figure: the value a widget is about.
    static func value(_ size: CGFloat, alignment: TextStyle.Alignment = .leading, vertical: TextStyle.VerticalAlignment = .center,
                      weight: NSFont.Weight = .semibold, tone: Tone = .primary, widest: String? = nil, unit: String? = nil) -> TextSlot {
        TextSlot(size: size, least: 9, weight: weight, design: .rounded, alignment: alignment, vertical: vertical, tone: tone,
                 hasEvenDigits: true, widest: widest, unit: unit)
    }

    /// A name: what the widget, or its main part, is called.
    static func name(_ size: CGFloat, alignment: TextStyle.Alignment = .leading) -> TextSlot {
        TextSlot(size: size, least: max(size * 0.72, 8), weight: .semibold, alignment: alignment)
    }

    /// A caption: a word beside or over the value.
    static func caption(_ size: CGFloat, alignment: TextStyle.Alignment = .leading) -> TextSlot {
        TextSlot(size: size, least: max(size * 0.75, 7.5), weight: .medium, alignment: alignment, tone: .secondary)
    }
}

/// How a widget draws one of its buttons. Its frame is the button's round shape; a symbol without a shape stands in it.
nonisolated struct ButtonSlot: Equatable, Hashable, Sendable {
    /// Where it keeps to as its look makes it wider: a button in the widget's bottom-leading corner grows from that corner.
    var anchor: UnitPoint = .center
    /// The symbol's size without a shape, as a share of the frame's shorter side.
    var symbolShare: CGFloat = 0.62
    /// Its size on a shape; nil: every button's (`WidgetButton.shapedShare`).
    var shapedShare: CGFloat?
    /// Its width to its height as a capsule.
    var capsule = WidgetPlacement.capsuleRatio
    /// How large its shape is, where that is not its frame's shorter side.
    var shapeSide: CGFloat?
    /// It keeps its frame whatever its look's shape and size.
    var keepsFrame = false
}

/// Every part of a widget in a room.
nonisolated struct WidgetLayout: Equatable, Sendable {
    var slots: [WidgetSlot] = []

    subscript(_ id: ElementID) -> WidgetSlot? { slots.first { $0.id == id } }
}

// MARK: Boxes

nonisolated extension TextSlot {
    /// How far letters reach over their capitals (an accent) and under their line, as shares of their size: a figure's hardly do.
    private var reach: (up: CGFloat, down: CGFloat) { hasEvenDigits ? (0.03, Self.figureHang) : (0.19, 0.21) }
    /// A comma's under a figure.
    static let figureHang: CGFloat = 0.1

    /// The box round a text whose letters stand in `frame`, no further than `free`: they stay where they are in it.
    fileprivate func boxed(_ room: CGRect, free: ClosedRange<CGFloat>) -> CGRect {
        // (A box reaches further under a figure than over it: in the middle of more room than its letters take, up by half of that.)
        let more = vertical == .center ? min((reach.down - reach.up) * size, max(room.height - LayoutKit.band(size), 0)) / 2 : 0
        let frame = room.offsetBy(dx: 0, dy: -max(more, 0))
        // (Letters that start at the top of their room start there in the box: an accent pushes its own line down.)
        let up = vertical == .top ? 0 : reach.up * size
        let top = max(frame.minY - up, min(free.lowerBound, frame.minY)), bottom = min(frame.maxY + reach.down * size, max(free.upperBound, frame.maxY))
        return CGRect(x: frame.minX, y: top, width: frame.width, height: bottom - top)
    }
}

nonisolated extension WidgetLayout {
    /// Every text in a box: all the room its layout has for it, the same whatever it reads. The letters go into it, up to
    /// their size.
    func boxed(in room: WidgetRoom) -> WidgetLayout {
        var layout = self
        for index in slots.indices {
            guard var text = slots[index].text, !text.isBox else { continue }
            let frame = slots[index].frame
            // Up and down to five points before the widget's edge — a large figure in its corner, which has only a comma's room
            // under it, all but to that — and half the way to a text over or under it, all of it to anything else.
            let edge = text.hasEvenDigits ? 1 : NowPlayingLayout.gap
            var low = edge - room.padding, high = room.height + room.padding - edge
            for (other, slot) in slots.enumerated() where other != index && slot.frame.minX < frame.maxX && slot.frame.maxX > frame.minX {
                let share: CGFloat = slot.text == nil ? 1 : 0.5
                if slot.frame.maxY <= frame.minY + 0.01 { low = max(low, frame.minY - (frame.minY - slot.frame.maxY) * share) }
                if slot.frame.minY >= frame.maxY - 0.01 { high = min(high, frame.maxY + (slot.frame.minY - frame.maxY) * share) }
            }
            layout.slots[index].frame = text.boxed(frame, free: min(low, high)...max(low, high))
            text.isBox = true
            layout.slots[index].content = .text(text)
        }
        return layout
    }
}
