import SwiftUI

/// A readout (Memory, the battery's figures…), three cells wide on one row: its symbol over a caption that names it, and its
/// value at the row's end.
///
/// Where the parts are goes by the kind and the widget's size, never by what it reads or how large the island is.
nonisolated enum ReadingLayout {
    static func layout(_ widget: IslandWidget, _ room: WidgetRoom) -> WidgetLayout {
        let rect = CGRect(x: room.textMargin, y: 0, width: room.width - 2 * room.textMargin, height: room.height)
        let figure = figureSize(room), caption = LayoutKit.points(room.height, 0.375, 10.5...15), gap: CGFloat = 6
        let width = endWidth(widget.kind, figure, caption: caption, in: rect.width, gap: gap)
        let side = (caption * 1.4).rounded(), band = LayoutKit.band(caption), between = room.height * 0.1
        let top = (room.height - side - between - band) / 2
        let words = CGRect(x: rect.minX, y: top + side + between, width: max(rect.width - width - gap, 1), height: band)
        return WidgetLayout(slots: [
            symbol(widget.kind, side: side, x: rect.minX, y: top),
            .text(.label, words, .caption(caption)),
            .text(.value, CGRect(x: rect.maxX - width, y: 0, width: width, height: room.height), value(figure, of: widget.kind)),
        ])
    }

    // MARK: Its texts

    /// The captions of a kind, in fewer and fewer words.
    static func captions(of kind: IslandWidgetKind) -> [String] {
        let chip = ChipSensors.shortName(ChipSensors.name)
        return switch kind {
        case .diskSpace: [String(localized: "Free Space"), String(localized: "Free")]
        case .memory: [String(localized: "Memory Used"), String(localized: "Memory")]
        case .chipTemperature: [String(localized: "\(chip) Chip"), chip]
        case .batteryHealth: [String(localized: "Battery Health"), String(localized: "Health")]
        case .batteryPower: [String(localized: "Power")]
        default: []
        }
    }

    /// What a value ends in, set smaller than its figures.
    private static func unit(of kind: IslandWidgetKind) -> String? {
        switch kind {
        case .memory, .diskSpace: "\u{a0}GB"
        case .batteryPower: "\u{a0}W"
        case .chipTemperature: isFahrenheit ? nil : "\u{202f}°C"
        default: nil
        }
    }

    /// Read without its letter there ("115°"), and in three figures. (Asked anew each time: the values follow System
    /// Settings at once, and their room with them.)
    private static var isFahrenheit: Bool { Locale.current.measurementSystem == .us }

    /// About the longest a value comes to read, but for its unit.
    private static func longest(_ kind: IslandWidgetKind) -> String {
        switch kind {
        case .diskSpace: "888"
        case .batteryPower: "+8.8"
        case .batteryHealth: IslandFormat.percent(0.88)
        case .chipTemperature: isFahrenheit ? "188°" : "88"
        default: "8.8"
        }
    }

    /// One that comes now and then, longer than those a value is sized by: with room beside its words it has that.
    private static func rare(_ kind: IslandWidgetKind) -> String? {
        switch kind {
        case .chipTemperature where !isFahrenheit: "108"
        case .batteryHealth: IslandFormat.percent(1)
        default: nil
        }
    }

    /// How wide `reading` is with its unit, `points` large.
    private static func width(of reading: String, _ kind: IslandWidgetKind, _ points: CGFloat) -> CGFloat {
        let text = reading + (unit(of: kind) ?? "")
        var width: CGFloat = 1, end = text.startIndex
        for unit in value(points, of: kind).units(in: text) {
            width += TextMeasure.width(String(text[end..<unit.lowerBound]), size: points, weight: .semibold, isFigure: true)
                + TextMeasure.width(String(text[unit]), size: points * TextSlot.unitShare, weight: .medium, isFigure: true)
            end = unit.upperBound
        }
        return (width + TextMeasure.width(String(text[end...]), size: points, weight: .semibold, isFigure: true)).rounded(.up)
    }

    private static func value(_ points: CGFloat, of kind: IslandWidgetKind) -> TextSlot {
        var slot = TextSlot.value(points, alignment: .trailing)
        // (A percent sign is no word, which the others are known by.)
        if kind == .batteryHealth { slot.unit = percentSign } else { slot.hasSmallUnits = true }
        return slot
    }

    /// What this Mac writes after a share in percent; nil: it is before it.
    private static let percentSign = IslandFormat.percent(0.88).split(whereSeparator: \.isNumber).last.map(String.init)

    /// A value on its row's height: a little larger the longer the row is.
    private static func figureSize(_ room: WidgetRoom) -> CGFloat {
        LayoutKit.points(room.height, min(max(0.62 + room.width / room.height * 0.039, 0.857), 1), 20...35)
    }

    /// The room a value `figure` large has at the end of a row `length` long, `gap` after the caption `points` large: its
    /// longest reading's, and a rare one's as far as the words leave it that.
    private static func endWidth(_ kind: IslandWidgetKind, _ figure: CGFloat, caption points: CGFloat, in length: CGFloat, gap: CGFloat) -> CGFloat {
        let own = min(width(of: longest(kind), kind, figure), length * 0.6)
        guard let rare = rare(kind) else { return own }
        let captions = captions(of: kind).map { TextMeasure.width($0, size: points, weight: .medium).rounded(.up) + 1 }
        let words = captions.first { $0 + gap + own <= length } ?? captions.last ?? 0
        return max(own, min(width(of: rare, kind, figure), length - words - gap))
    }

    // MARK: The symbol

    /// The symbol a kind has nearly always: its place goes by its ink. (One it has at times is moved to the same line as it
    /// is drawn, `ReadingWidget`.)
    static func symbol(of kind: IslandWidgetKind) -> String {
        switch kind {
        case .chipTemperature: "thermometer.medium"
        case .memory: "memorychip"
        case .diskSpace: "internaldrive.fill"
        case .batteryHealth: "heart.fill"
        default: "bolt.fill"
        }
    }

    /// Where that symbol's ink starts across its frame, as a share of it.
    private static func inkStart(of kind: IslandWidgetKind) -> CGFloat {
        switch kind {
        case .chipTemperature: 0.27
        case .memory: 0.08
        case .diskSpace: 0.07
        case .batteryHealth: 0.08
        default: 0.22
        }
    }

    /// The symbol `side` large at the start of the widget's letters, its ink on their line.
    private static func symbol(_ kind: IslandWidgetKind, side: CGFloat, x: CGFloat, y: CGFloat) -> WidgetSlot {
        .button(.symbol, CGRect(x: x + 0.5 - side * inkStart(of: kind), y: y, width: side, height: side), ButtonSlot(symbolShare: 0.8))
    }
}
