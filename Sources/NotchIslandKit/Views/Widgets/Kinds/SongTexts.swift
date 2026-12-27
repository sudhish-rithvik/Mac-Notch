import SwiftUI

/// How a song's title and artist share Now Playing's room (`NowPlayingLayout`), whatever they are called.
///
/// - **Whole, always.** On one line or on more, as large as there is room for; only what is added to a title goes ("(feat. …)",
///   "- Remastered"), where all of it would be set much smaller, and the last of many performers.
/// - **In the same two boxes whatever plays** (`NowPlayingLayout`): shared out otherwise only for a song not to be read in them.
/// - **The title comes first**: the artist's letters are never larger than its.
@MainActor enum SongTexts {
    /// The smallest letters that are read at a glance: smaller only where there is no more room.
    private static let readable: CGFloat = 9

    /// `room` told of the song, in the words the widget shows there.
    static func fit(_ title: String, artist: String, of widget: IslandWidget, in room: WidgetRoom) -> WidgetRoom {
        var room = room
        // A song that names no artist has no empty line under its title.
        if artist.isEmpty { room.hidden.insert(.artist) }
        func set(_ title: String, _ artist: String) -> Fitted { fitted(SongRoom(title: title, artist: artist), widget, room) }
        let name = wording(of: SongTitle.wordings(title, by: artist).map(whole)) { title in
            let now = set(title, artist)
            return now.title.map { ($0, now.size) }
        }
        let by = performers(Array(sequence(first: artist, next: SongTitle.withoutLast))) { artist in
            let now = set(name, artist)
            return now.artist.map { ($0, now.title?.points) }
        }
        return set(name, by).room
    }

    // MARK: In which words

    /// The first of `titles` that is read well as `set` has it, on a line or two, and how large it would be; none is: the last. Too
    /// small to be read even so, it is without what a video says of itself after its name ("… | The Late Show").
    private static func wording(of titles: [String], _ set: (String) -> (FittedText, CGFloat)?) -> String {
        var last = titles.first ?? ""
        for title in titles {
            last = title
            guard let (text, size) = set(title) else { return last }
            if !text.isCut, text.lines.count <= 2, text.points >= min(size * 0.8, 12) { return title }
        }
        guard let (small, _) = set(last), small.isCut || small.points < 8 || small.lines.count > (small.points < 10 ? 4 : .max),
              let name = SongTitle.name(last), let (next, _) = set(name), isBetter(next, small) else { return last }
        return name
    }

    /// The first of `artists` that is read well as `set` has it, over it a title so large: as many performers go as it takes, no
    /// more. None is: the one read best.
    private static func performers(_ artists: [String], _ set: (String) -> (FittedText, CGFloat?)?) -> String {
        guard var best = artists.first, var (text, _) = set(best) else { return artists.first ?? "" }
        for (index, artist) in artists.enumerated() {
            guard let (next, title) = set(artist) else { break }
            if isBetter(next, text) { (best, text) = (artist, next) }
            if !next.isCut, next.points >= min(7.5, index == 0 ? .infinity : title ?? .infinity) { return artist }
        }
        return best
    }

    /// Whether a text is better read as `next` than as `was`: whole, or larger.
    private static func isBetter(_ next: FittedText, _ was: FittedText) -> Bool { was.isCut != next.isCut ? was.isCut : next.points > was.points }

    /// No line starts with the sign between two names, nor with a number that belongs to the word before it ("GTA VI", "Part 2").
    private static func whole(_ title: String) -> String {
        title.replacingOccurrences(of: #" (?=[|–—-] |([IVX]{2,4}|\d{1,3})\b)"#, with: "\u{00A0}", options: .regularExpression)
    }

    // MARK: One song in a room

    /// A room told of a song, and how its texts are set there.
    private struct Fitted {
        var room: WidgetRoom
        var title: FittedText?
        var artist: FittedText?
        /// How large the title would be.
        var size: CGFloat = 0
    }

    /// The last ones: a widget is drawn again and again with one song, and every step of a drag asks for the same.
    private static var known: [(song: SongRoom, widget: IslandWidget, room: WidgetRoom, fitted: Fitted)] = []

    private static func fitted(_ song: SongRoom, _ widget: IslandWidget, _ room: WidgetRoom) -> Fitted {
        var room = room
        room.song = song
        if let last = known.first(where: { $0.song == song && $0.room == room && $0.widget == widget }) { return last.fitted }
        let fitted = make(song, widget, room)
        // (One of many performers is tried with fewer and fewer of them.)
        if known.count >= 64 { known.removeFirst(16) }
        known.append((song, widget, room, fitted))
        return fitted
    }

    private static func make(_ song: SongRoom, _ widget: IslandWidget, _ room: WidgetRoom) -> Fitted {
        var now = Fitted(room: room)
        shareOut(song, widget, &now.room)
        if let title = part(.trackInfo, widget, now.room) {
            now.title = WidgetText.fitted(title, text: song.title)
            now.size = title.text?.size ?? 0
        }
        now.room.song?.artistLimit = now.title?.points
        now.artist = part(.artist, widget, now.room).map { WidgetText.fitted($0, text: song.artist) }
        return now
    }

    /// The room of `song`'s texts shared out by how long they are, where they are not read in the boxes they have there.
    private static func shareOut(_ song: SongRoom, _ widget: IslandWidget, _ room: inout WidgetRoom) {
        guard let title = part(.trackInfo, widget, room), let artist = part(.artist, widget, room),
              !isRead(song.title, title, from: readable) || !isRead(song.artist, artist, from: readable - 1) else { return }
        let area = title.slot.frame.union(artist.slot.frame)
        let boxes = share(area, gap: NowPlayingLayout.gap, Text(song.title, title, in: area), Text(song.artist, artist, in: area))
        room.song?.titleBox = boxes.0
        room.song?.artistBox = boxes.1
    }

    /// Whether `text` is whole in the box every song has there, at least `least` large.
    private static func isRead(_ text: String, _ part: PlacedPart, from least: CGFloat) -> Bool {
        let fitted = WidgetText.fitted(part, text: text)
        return !fitted.isCut && fitted.points >= min(least, part.text?.size ?? least) - TextFit.step
    }

    private static func part(_ id: ElementID, _ widget: IslandWidget, _ room: WidgetRoom) -> PlacedPart? {
        WidgetPlacement.parts(of: widget, in: room).first { $0.id == id }
    }

    // MARK: Sharing a room

    /// One of the two, and how large its letters are at most on so many lines.
    private struct Text {
        var text: String
        var slot: TextSlot
        /// How large it is whole on one line, on two…; 0: not to be read.
        var whole: [CGFloat]
        /// How large it would be.
        var size: CGFloat { slot.size }

        init(_ text: String, _ part: PlacedPart, in area: CGRect) {
            self.text = text
            slot = part.text ?? TextSlot(size: 1)
            whole = TextFit.whole(text, width: part.slot.frame.width, lines: 4, slot: slot)
            // A very long text goes on as many lines as there are.
            if (whole.last ?? 0) < SongTexts.readable, whole.count == 4 {
                whole = TextFit.whole(text, width: part.slot.frame.width, lines: min(max(Int(area.height / (6 * LayoutKit.linePitch)), 4), 10), slot: slot)
            }
        }

        func share(_ lines: Int) -> CGFloat { TextFit.share(of: text, lines: lines, slot: slot) }
        /// How tall its box is, on a whole point: up, so its letters are as large as said.
        func box(_ points: CGFloat, _ lines: Int) -> CGFloat { (points * share(lines) - TextFit.slack).rounded(.up) }
    }

    /// How tall the title's box and the artist's are in `area`: on as many lines each as makes both read best.
    private static func share(_ area: CGRect, gap: CGFloat, _ title: Text, _ artist: Text) -> (CGFloat, CGFloat) {
        let free = area.height - gap
        var best: (score: CGFloat, title: CGFloat, artist: CGFloat) = (-.infinity, title.box(title.size, 1), artist.box(artist.size, 1))
        for (i, whole) in title.whole.enumerated() where whole > 0 {
            for (j, other) in artist.whole.enumerated() where other > 0 {
                let above = title.share(i + 1), below = artist.share(j + 1)
                var name = whole, by = min(min(other, whole), NowPlayingLayout.mostOfArtist(area) / below)
                if name * above + by * below > free {
                    // Both as much smaller — the artist to where it is still read.
                    let factor = free / (name * above + by * below)
                    by = max(by * factor, min(by, 8))
                    name = min((free - by * below) / above, name)
                    if by > name { (name, by) = (free / (above + below), free / (above + below)) }
                }
                guard name > 1, by > 1 else { continue }
                // Small letters, on many lines above all, are hard to read.
                let small = max(readable - name, 0) * 0.1 * CGFloat(max(i, 1)) + max(readable - 1 - by, 0) * 0.15
                let score = name / title.size + 0.45 * by / artist.size - 0.05 * CGFloat(i) - 0.12 * CGFloat(j) - small
                if score > best.score { best = (score, title.box(name, i + 1), artist.box(by, j + 1)) }
            }
        }
        return (best.title, best.artist)
    }
}
