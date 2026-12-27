import SwiftUI

/// Now Playing: the cover, the title and the artist, the playback line and the buttons in a column beside the cover
/// (`NowPlayingLayout`), the title and the artist as large as the song lets them be (`SongTexts`).
struct NowPlayingWidget: View {
    let widget: IslandWidget
    let room: WidgetRoom

    @Environment(AppModel.self) private var model

    var body: some View {
        let media = model.media, item = media.item
        // Nothing plays: the song last played in Music, offered again.
        let again = item == nil ? Self.listenAgain(model) : nil
        // Nothing to name, neither playing nor to hear again: the widget's own words, shorter where there is less room.
        let isEmpty = item == nil && again == nil
        let title = Self.title(item, again: again), artist = Self.subtitle(item, again: again)
        let told = SongTexts.fit(title, artist: artist, of: widget, in: item == nil ? Self.idleRoom(room, again: again != nil) : room)
        WidgetCanvas(widget: widget, room: told) { part in
            switch part.id {
            case .artwork: artwork(part)
            case .trackInfo:
                WidgetText(part: part, text: told.song?.title ?? title, shorter: isEmpty ? [String(localized: "Not Playing")] : [])
            case .artist:
                WidgetText(part: part, text: told.song?.artist ?? artist, shorter: isEmpty ? [String(localized: "Play some music."), String(localized: "Play music")] : [])
            case .progress:
                if let item {
                    PlaybackScrubber(clock: media.clock, duration: item.duration, isPlaying: media.isPlaying, track: item.title + "\n" + item.artist)
                }
            default:
                if item != nil {
                    button(part, media)
                } else if part.id == .playbackButtons {
                    idle(part, media, again)
                }
            }
        }
        .whileShown { withoutAnimation { media.refreshPosition() } }
        .task(id: again?.title) { if again != nil { media.loadListenAgainCover() } }
    }

    /// The parts there only with a track: without one, Listen Again and Open Music take their room.
    private static let playingParts: Set<ElementID> = [.progress, .previousButton, .nextButton]

    /// The room without a track; `again`, with Listen Again's words in it: as wide as its small button is.
    static func idleRoom(_ room: WidgetRoom, again: Bool) -> WidgetRoom {
        var room = room.hiding(playingParts)
        if again { room.words[.playbackButtons] = (TextMeasure.width(listenAgain, size: 11, weight: .semibold) + 20).rounded(.up) }
        return room
    }

    private static let listenAgain = String(localized: "Listen Again")

    /// The cover, a little see-through; at the widget's edges, cut to its outline.
    private func artwork(_ part: PlacedPart) -> some View {
        let frame = part.frame
        return NowPlayingArtwork(size: frame.size, radius: max(room.corners.topLeading - room.padding - max(frame.minX, 0), 5))
            .opacity(0.69)
            .clipShape(PartOutline(widget: room.whole.offsetBy(dx: -frame.minX, dy: -frame.minY), corners: room.corners))
    }

    /// Previous, play or pause, next.
    private func button(_ part: PlacedPart, _ media: MediaController) -> some View {
        let (symbol, title, command): (String, String, MediaCommand) = switch part.id {
        case .previousButton: ("backward.fill", String(localized: "Previous"), .previous)
        case .nextButton: ("forward.fill", String(localized: "Next"), .next)
        default: (media.isPlaying ? "pause.fill" : "play.fill", media.isPlaying ? String(localized: "Pause") : String(localized: "Play"), .togglePlayPause)
        }
        return WidgetButton(part: part, symbol: symbol, title: title) { media.send(command) }
    }

    /// While nothing plays: a button that plays the last song again — the words, not a symbol (asked for) —
    /// or opens the player.
    @ViewBuilder private func idle(_ part: PlacedPart, _ media: MediaController, _ again: LastPlayedTrack?) -> some View {
        if again != nil {
            Button(Self.listenAgain) { media.listenAgain() }
                .lineLimit(1)
                .islandButton()
                .help("Show the last song in Music")
                .fixedSize()
        } else {
            WidgetButton(part: part, symbol: "arrow.up.forward.app", title: String(localized: "Open Music")) { media.openPlayerApp() }
        }
    }

    /// The song Listen Again offers while nothing plays: the one last played in Music.
    static func listenAgain(_ model: AppModel) -> LastPlayedTrack? {
        guard model.media.item == nil, model.preferences.listenAgain else { return nil }
        return model.media.lastPlayed
    }

    static func title(_ item: NowPlayingItem?, again: LastPlayedTrack? = nil) -> String {
        guard let item else { return again.map { line($0.title) } ?? String(localized: "Nothing Playing") }
        let title = line(item.title)
        return title.isEmpty ? String(localized: "Unknown Title") : title
    }

    /// As players write them, some with breaks and rows of spaces in them, on one line.
    private static func line(_ text: String) -> String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    private static func named(_ artist: String, or album: String) -> String { line(artist).isEmpty ? line(album) : line(artist) }

    static func subtitle(_ item: NowPlayingItem?, again: LastPlayedTrack? = nil) -> String {
        guard let item else {
            guard let again else { return String(localized: "Music you play appears here.") }
            return named(again.artist, or: again.album)
        }
        return named(item.artist, or: item.album)
    }
}

/// The widget's outline from a part's corner.
nonisolated private struct PartOutline: Shape {
    /// The whole widget, in the part's own points.
    let widget: CGRect
    let corners: RectangleCornerRadii

    func path(in rect: CGRect) -> Path {
        return UnevenRoundedRectangle(cornerRadii: corners, style: .continuous).path(in: widget)
    }
}

/// The cover (a click opens the player), or a note while nothing plays.
struct NowPlayingArtwork: View {
    let size: CGSize
    let radius: CGFloat

    @Environment(AppModel.self) private var model

    var body: some View {
        let media = model.media
        Group {
            if let item = media.item {
                ArtworkView(image: media.artwork, bundleIdentifier: item.bundleIdentifier, minimumRadius: radius, drawsAsPicture: true)
                    // The whole cover: its layer takes no clicks (`CoverLayerView`).
                    .contentShape(.rect)
                    .onTapGesture { media.openPlayerApp() }
                    .help("Open the player")
                    // The cover hides itself from VoiceOver: here it is a button.
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Open the player"))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { media.openPlayerApp() }
            } else if NowPlayingWidget.listenAgain(model) != nil {
                // The last song's own cover, no note: a click plays it again.
                ArtworkView(image: media.lastPlayedArtwork, bundleIdentifier: ScriptablePlayer.music.bundleID, minimumRadius: radius, drawsAsPicture: true)
                    .contentShape(.rect)
                    .onTapGesture { media.listenAgain() }
                    .help("Show the last song in Music")
                    // The cover hides itself from VoiceOver: here it is a button.
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Show the last song in Music"))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { media.listenAgain() }
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: min(size.width, size.height) * 0.36))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.white.opacity(0.06), in: .rect(cornerRadius: radius))
            }
        }
        .frame(width: size.width, height: size.height)
    }
}

/// A made-up song, for the pictures of the app: nothing of what this Mac plays.
enum SampleSong {
    static let item = NowPlayingItem(title: "Island Lights", artist: "The Notches", album: "Liquid Glass", duration: 214, artworkData: nil, bundleIdentifier: nil)
    static let cover = NSImage(size: NSSize(width: 256, height: 256), flipped: false) { rect in
        NSGradient(starting: .systemPink, ending: .systemOrange)?.draw(in: rect, angle: -45)
        return true
    }
}
