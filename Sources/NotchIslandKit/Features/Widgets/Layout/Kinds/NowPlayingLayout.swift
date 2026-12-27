import SwiftUI

/// Now Playing, by the same few rules whatever plays:
///
/// - **Five points between any two parts**, and from a part to the widget's edge (further only where its corner is rounder).
/// - **The cover is as large as the widget lets it be**: flush with the leading edge, the widget's whole height.
/// - **One column beside it**: the title, the artist, the playback line and the buttons, about one middle.
/// - **A text's box is all the room there is for it**, the same whatever plays; only a song that could not be read in the two
///   has them shared out otherwise (`SongTexts`). The title's letters are a hair larger than the artist's, however short it is.
/// - **The buttons beside Play are capsules**, half again as wide as tall.
nonisolated struct NowPlayingLayout {
    /// Between two parts.
    static let gap: CGFloat = 5
    /// The playback line with its times under it (`ScrubberPlaces`).
    static let line: CGFloat = 18

    static func layout(_ widget: IslandWidget, _ room: WidgetRoom) -> WidgetLayout { NowPlayingLayout(widget: widget, room: room).layout }

    let widget: IslandWidget
    let room: WidgetRoom
    /// The widget with its padding: everything here is measured from its top-leading corner.
    private var width: CGFloat { room.outer.width }
    private var height: CGFloat { room.outer.height }
    /// Listen Again, by how wide its words are.
    private var words: CGFloat? { room.words[.playbackButtons] }
    private var hasLine: Bool { !room.hidden.contains(.progress) }
    /// Nothing plays and there is nothing to hear again: the widget's own few words, on a line each, and the button that opens Music.
    private var isResting: Bool { words == nil && !hasLine }

    private var layout: WidgetLayout {
        WidgetLayout(slots: ([cover] + (isResting ? resting : song)).map { slot in
            var slot = slot
            slot.frame = slot.frame.offsetBy(dx: -room.padding, dy: -room.padding)
            slot.edges = slot.edges?.offsetBy(dx: -room.padding, dy: -room.padding)
            return slot
        })
    }

    /// Flush with the widget's leading edge, as wide as it is tall.
    private var cover: WidgetSlot {
        var slot = WidgetSlot.drawing(.artwork, CGRect(x: Self.gap, y: Self.gap, width: height - 2 * Self.gap, height: height - 2 * Self.gap))
        slot.edges = CGRect(x: 0, y: 0, width: height, height: height)
        return slot
    }

    /// Where the column beside the cover starts.
    private var start: CGFloat { height + Self.gap }

    // MARK: The buttons

    /// How tall the buttons beside Play are, as a share of it (`ButtonLook.sideGlass`).
    private static let lower = ButtonLook.sideGlass.size

    /// Play, `side` large, with previous and next beside it where they are shown: about `center`, on one middle.
    private func buttons(side: CGFloat, about center: CGFloat, middle: CGFloat) -> [WidgetSlot] {
        let small = CGSize(width: (side * Self.lower * WidgetPlacement.capsuleRatio).rounded(), height: (side * Self.lower).rounded())
        let away = side / 2 + Self.gap + small.width / 2
        func beside(_ id: ElementID, _ x: CGFloat) -> WidgetSlot {
            .button(id, CGRect(x: x - small.width / 2, y: middle - small.height / 2, width: small.width, height: small.height),
                    ButtonSlot(symbolShare: 0.62 / Self.lower, capsule: small.width / (side * Self.lower), shapeSide: side))
        }
        let play = WidgetSlot.button(.playbackButtons, CGRect(x: center - side / 2, y: middle - side / 2, width: side, height: side),
                                     ButtonSlot(shapedShare: 0.42, capsule: 1, shapeSide: side))
        guard hasLine else { return [play] }
        return [beside(.previousButton, center - away), play, beside(.nextButton, center + away)]
    }

    // MARK: The title and the artist

    /// The artist's letters to the title's: nearly as large, whatever plays.
    private static let artistShare: CGFloat = 0.9

    /// The two over each other in `area`, each as wide as that, no room left over. `size`: the largest the title's letters are.
    /// `isLow`: they stand on what is under them; else about the middle.
    private func texts(in area: CGRect, size title: CGFloat, share: CGFloat = artistShare, isLow: Bool = false) -> [WidgetSlot] {
        let artist = (title * share * 2).rounded() / 2
        // (On whole points.)
        let left = area.minX.rounded(.up), top = area.minY.rounded(.up)
        let area = CGRect(x: left, y: top, width: max(area.maxX.rounded(.down) - left, 1), height: max(area.maxY.rounded(.down) - top, 1))
        // (The widget's own words are chosen to go into their boxes.)
        let song = isResting ? nil : room.song
        var name = TextSlot.name(title, alignment: .center), by = TextSlot.caption(artist, alignment: .center)
        (name.sharesRoom, by.sharesRoom, name.isBox, by.isBox) = (true, true, true, true)
        (name.tone, by.weight) = (.cover, .bold)
        (name.least, by.least, by.limit) = (Self.leastLetters, Self.leastLetters, song?.artistLimit)
        guard !room.hidden.contains(.artist) else { return [.text(.trackInfo, area, name)] }
        // The same with every song, unless it could not be read so.
        let upper = song?.titleBox ?? Self.box(title), lower = min(song?.artistBox ?? Self.box(artist), Self.mostOfArtist(area))
        // (A little more of what is left over the title: its second line goes there. The widget's own words have none.)
        let free = max(area.height - Self.gap - lower - upper, 0), foot = isLow ? 0 : ((free - (isResting ? 0 : min(free / 3, title))) / 2).rounded(.down)
        let second = CGRect(x: area.minX, y: area.maxY - lower - foot, width: area.width, height: lower + foot)
        let first = CGRect(x: area.minX, y: area.minY, width: area.width, height: max(second.minY - Self.gap - area.minY, 1))
        (name.vertical, by.vertical) = (.bottom, .top)
        return [.text(.trackInfo, first, name), .text(.artist, second, by)]
    }

    /// The artist has half of their room at most.
    static func mostOfArtist(_ area: CGRect) -> CGFloat { (area.height / 2).rounded(.down) }

    /// The smallest letters get, rather than lose a word.
    private static let leastLetters: CGFloat = 4

    /// How tall a box is for one line of letters, with room for what hangs under it.
    private static func box(_ points: CGFloat) -> CGFloat { (points * 0.92).rounded(.up) }

    /// Letters as large as a share of the height, in half points.
    private func letters(_ share: CGFloat, _ range: ClosedRange<CGFloat>) -> CGFloat { LayoutKit.points(height, share, range) }

    // MARK: A song

    /// From the top: the title, the artist, the line, the buttons; or, with nothing playing, Listen Again under the last song.
    private var song: [WidgetSlot] {
        // Without the line everything else is a little larger.
        let play = min(letters(hasLine ? 0.24 : 0.28, 27...46).rounded(), height * 0.45).rounded(), top: CGFloat = 7
        let across = CGRect(x: start, y: height - Self.gap - play, width: width - sideInset(play) - start, height: play)
        var slots: [WidgetSlot], bottom = across.minY - Self.gap
        if let words {
            slots = [.button(.playbackButtons, CGRect(x: across.midX - words / 2, y: across.minY, width: words, height: play), ButtonSlot(keepsFrame: true))]
        } else {
            slots = buttons(side: play, about: across.midX, middle: across.midY)
        }
        if hasLine {
            slots.append(.drawing(.progress, CGRect(x: across.minX, y: bottom - Self.line, width: across.width, height: Self.line)))
            bottom -= Self.line + Self.gap
        }
        // (A wide one's letters are larger, and those over Listen Again: there is nothing else to see.)
        let size = letters((words == nil ? 0.115 : 0.13) * min(max(across.width / (height * 1.6), 1), 1.3), 12...28)
        return slots + texts(in: CGRect(x: across.minX, y: top, width: across.width, height: bottom - top), size: size, isLow: hasLine)
    }

    /// From the widget's side to the column: where the round end of a button `play` tall in its corner would be cut by its
    /// curve, further in.
    private func sideInset(_ play: CGFloat) -> CGFloat {
        let radius = play * Self.lower / 2, curve = min(room.radius(.bottomTrailing), height / 2)
        let down = curve - Self.gap - play / 2, reach = curve - (Self.gap - 1) - radius
        guard down > 0 else { return Self.gap }
        return max(curve - radius - max(reach * reach - down * down, 0).squareRoot(), Self.gap).rounded()
    }

    // MARK: Nothing plays

    /// The second line's letters to the first's: it only says what to do.
    private static let hintShare: CGFloat = 0.77
    /// From the ends of the words to the cover's edge and the widget's, over the gap.
    private static let sideOfWords: CGFloat = 6

    /// The words and the button one under the other, in the middle of the room beside the cover.
    private var resting: [WidgetSlot] {
        let across = width - start - Self.gap
        // (In a wide one they are a little larger, as a song's are.)
        let title = min(letters(0.147 * min(max(across / (height * 1.7), 1), 1.12), 13...30), max((across * 0.16 * 2).rounded() / 2, 12))
        let play = letters(0.28, 26...46).rounded(), tall = (Self.box(title) + Self.box(title * Self.hintShare) + Self.gap).rounded(.up)
        let free = height - tall - play, gap = min(max((free / 3).rounded(), Self.gap), 12), top = ((free - gap) / 2).rounded()
        return buttons(side: play, about: start + across / 2, middle: height - top - play / 2)
            + texts(in: CGRect(x: start + Self.sideOfWords, y: top, width: across - 2 * Self.sideOfWords, height: tall), size: title, share: Self.hintShare)
    }
}
