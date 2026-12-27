import CoreGraphics

/// The user's size preference. Only the expanded panel scales: compact and
/// banner shapes must hug the physical notch whatever the preference says.
nonisolated enum IslandScale: String, Sendable, CaseIterable, Identifiable, Codable {
    case extraSmall
    case small
    case compact
    case standard
    case large

    var id: String { rawValue }

    var factor: CGFloat {
        switch self {
        case .extraSmall: 0.72
        case .small: 0.8
        case .compact: 0.9
        case .standard: 1.0
        case .large: 1.15
        }
    }
}

/// Island geometry as a pure function of the notch size and the scale.
///
/// This is the single source of truth for sizes: the views draw with it, the
/// window controller stages frames with it and the pointer monitor hit-tests
/// with it, so the three can never drift apart (legacy recomputed the same
/// geometry in four places).
nonisolated struct IslandLayout: Sendable, Equatable {
    let notch: CGSize
    let scale: IslandScale
    /// The screen the island is on (zero when unknown): Settings takes most of it.
    var screen: CGSize = .zero
    /// The Now Playing pill's ears, as a part of their usual width (Music ▸ Now Playing).
    var nowPlayingWidth: CGFloat = 1
    /// How many agents stand outside what goes on beside the notch (`AgentCenter.placesBeside`): the music, a timer, a call.
    var agentsBeside = 0
    /// The new track's title under the notch, as a part of its usual size (Music ▸ New Song).
    var trackTitleSize: CGFloat = 1
    /// The new track in its larger look (`TrackTitleStyle.details`): the whole title in the cover's
    /// colour over the artist and the album, in a taller, wider row.
    var trackTitleDetailed = false
    /// What's New's rows on the topic it shows: its window is as high as they are.
    var whatsNewRows = 2
    /// The open panel's width and board height (Settings ▸ Widgets ▸ Size).
    var panel = PanelLayout()
    /// The shelf shows a file's preview under its files (Space on one): the panel is taller by
    /// `shelfPreviewGap` + `shelfPreviewHeight` on the shelf page.
    var shelfPreview = false
    /// What a coding agent asks, under the notch (`AgentCardMetrics`): as high as it is long.
    var agentCardHeight: CGFloat = 0
    /// What is going on under the open panel's widgets, a row each (`LiveStrip`).
    var liveRows = 0
    /// The MacBook screen's own factor (`DisplayProfile`): 1 on the reference Mac and on any
    /// screen that is not a known MacBook panel.
    var display: CGFloat = 1

    /// The screen is a known MacBook panel: Settings grows with it (see `size(for: .settings)`).
    var settingsFillsLikeReference = false

    /// Everything the open island scales by: the user's size times the screen's.
    var factor: CGFloat { scale.factor * display }

    /// The widest the panel may be on this screen, and the tallest.
    var maximumExpandedSize: CGSize {
        let screen = screen == .zero ? Self.fallbackScreen : screen
        return CGSize(width: screen.width - 2 * Self.settingsSideMargin,
                      height: (Self.expandedMaximumScreenShare * screen.height).rounded(.down))
    }

    /// The panel's own size, as the board's cells and the insets round them make it.
    var panelSize: CGSize {
        // Exactly as large as its cells (`PanelLayout`'s pitch) and the insets round them, rounded
        // so glass edges stay on the pixel grid; within the screen (`maximumExpandedSize`).
        // At the reference gap: another gap changes the cells inside, not the panel.
        let limit = maximumExpandedSize
        let span = CGSize(width: CGFloat(panel.columns) * pitch - Self.referenceGap,
                          height: CGFloat(panel.rows) * pitch - Self.referenceGap)
        let width = (span.width + 2 * Self.boardSideInset).rounded()
        let page = (Self.boardTopInset + span.height + Self.boardBottomInset).rounded()
        return CGSize(width: min(width, limit.width),
                      // The header band stays exactly the notch height.
                      height: notch.height + min(page, limit.height - notch.height))
    }

    /// The strip's line, the gap under it (over it is the page's own bottom inset), and the room round the rows in their tile;
    /// under the tile it is as under the widgets.
    static let liveLine: CGFloat = 1
    static let liveGap: CGFloat = 7
    static let liveInset: CGFloat = 3
    var liveRowHeight: CGFloat { max(34, (40 * factor).rounded()) }
    /// How much taller the panel is for what is going on; its widgets stay as they are.
    var liveStripHeight: CGFloat {
        liveRows == 0 ? 0 : Self.liveLine + Self.liveGap + 2 * Self.liveInset + CGFloat(liveRows) * liveRowHeight + Self.boardBottomInset
    }

    /// Between the shelf's buttons and the preview under them (the page's spacing).
    static let shelfPreviewGap: CGFloat = 8

    /// The shelf's preview (Space on a file): about three fifths of the panel's width high, as much
    /// as the screen leaves under the panel.
    var shelfPreviewHeight: CGFloat {
        let panel = panelSize
        let wanted = (panel.width * 0.6).rounded()
        return max(0, min(wanted, maximumExpandedSize.height - panel.height - Self.shelfPreviewGap))
    }

    // MARK: The board

    /// From the panel's sides to its board: the shoulder and the page's inset (`NotchSplit`'s
    /// `contentInset` with `Metrics.Expanded.horizontalInset`); above it the header and the page's
    /// top inset, under it its bottom inset (`Metrics.Expanded`).
    static let boardSideInset: CGFloat = 18
    static let boardTopInset: CGFloat = 8
    static let boardBottomInset: CGFloat = 8

    /// The gap the panel's insets are drawn for: a board with another gap is that much smaller or
    /// larger inside the same panel (`boardInset`), so the gap never changes the panel's size.
    static let referenceGap: CGFloat = 8

    /// From one cell to the next at this island's scale: a cell and the gap after it (whole points:
    /// the board is too, and its cells stay square). The panel is so many of these.
    var pitch: CGFloat { ((panel.cell + panel.gap) * factor).rounded() }
    /// Between two cells, in points at any scale (as the board draws it: `WidgetBoardGeometry`).
    var cellGap: CGFloat { panel.gap }

    /// How far the board sits inside the page's area (the panel less its insets) on each side: half
    /// the gap's difference from the reference one — the gap carves the widgets' room out of the
    /// cells, it does not make the panel larger or smaller.
    var boardInset: CGFloat { (cellGap - Self.referenceGap) / 2 }

    /// Glass extends this far above the window top, where it is clipped, so its
    /// top edge never shows a rim against the bezel.
    static let overdraw: CGFloat = 24
    /// Transparent slack around the island while animating: room for spring
    /// overshoot and the glass shadow.
    static let stageMargin: CGFloat = 28
    /// Slack kept after settling, so the glass shadow is not clipped.
    static let restingMargin: CGFloat = 10

    /// Banners need room for a symbol, a native slider and a value on one row.
    static let bannerMinimumWidth: CGFloat = 380
    /// The AirPods card (see `size(for: .banner(.airPods))`).
    static let airPodsBannerWidth: CGFloat = 400
    static let airPodsDetailHeight: CGFloat = 112
    static let coveringShoulder: CGFloat = 10
    /// The same over macOS's AirPods card, when the island covers it.
    static let airPodsCoveringDetailHeight: CGFloat = 1 + SystemVolumeCard.Kind.airPods.top + SystemVolumeCard.Kind.airPods.size.height

    /// The AirPods card lies on macOS's own (Settings ▸ Live Activities ▸ With macOS's own card).
    static var coversAirPodsCard: Bool { AirPodsSystemCard.current == .cover }
    /// The detail row a banner adds below the header band.
    static let bannerDetailHeight: CGFloat = 48
    /// The displays notice: a line saying what it is for, and the screens' bar under it.
    static let displayDetailHeight: CGFloat = 78
    static let displaySegmentWidth: CGFloat = 150
    static let displayBarInset: CGFloat = 28
    /// The new track's title: the row it adds under the pill, how much wider than the pill it is
    /// at each side, and the title's size — each times `trackTitleSize`.
    static let trackTitleRowHeight: CGFloat = 30
    static let trackTitleWidening: CGFloat = 36
    static let trackTitleFontSize: CGFloat = 14
    /// From the title's row to the island's sides, past the round lower corners.
    static let trackTitleSideInset: CGFloat = 16

    /// The larger look's two lines: its row, its widening at each side and the two lines' sizes.
    static let trackDetailRowHeight: CGFloat = 52
    static let trackDetailWidening: CGFloat = 64
    static let trackDetailFontSize: CGFloat = 15
    static let trackDetailSubtitleFontSize: CGFloat = 12.5

    /// The title's row and font at the size in use.
    var trackTitleRow: CGFloat {
        ((trackTitleDetailed ? Self.trackDetailRowHeight : Self.trackTitleRowHeight) * trackTitleSize).rounded()
    }
    var trackTitleFont: CGFloat {
        ((trackTitleDetailed ? Self.trackDetailFontSize : Self.trackTitleFontSize) * trackTitleSize * 2).rounded() / 2
    }
    /// The larger look's artist and album line.
    var trackSubtitleFont: CGFloat { (Self.trackDetailSubtitleFontSize * trackTitleSize * 2).rounded() / 2 }
    /// The larger look's lines, each a little taller than its letters.
    var trackTitleLine: CGFloat { (trackTitleFont * 1.4).rounded() }
    var trackSubtitleLine: CGFloat { (trackSubtitleFont * 1.4).rounded() }
    var trackTitleWidening: CGFloat {
        (trackTitleDetailed ? Self.trackDetailWidening : Self.trackTitleWidening) * trackTitleSize
    }
    /// The open panel is no taller than this share of the screen (and no wider than Settings may
    /// be): past it, its cells are drawn smaller to fit.
    static let expandedMaximumScreenShare: CGFloat = 0.62
    static let settingsSideMargin: CGFloat = 50
    static let settingsMaximum = CGSize(width: 1180, height: 740)
    static let settingsMinimum = CGSize(width: 820, height: 520)
    /// The screen Settings was designed on (the reference Mac, 13.6-inch Air at 1280 × 832).
    static let referenceScreen = CGSize(width: 1280, height: 832)
    /// Standing in for the screen before one is known (a 14-inch MacBook's default resolution).
    static let fallbackScreen = CGSize(width: 1512, height: 982)
    /// What's New's width against Settings'.
    static let whatsNewWidthShare: CGFloat = 0.8
    /// Its height beside the notch and the cards: the bar over them and the insets.
    static let whatsNewAround: CGFloat = 50

    /// Each ear of the recording pill: room for the time ("12:34") at a small size beside the notch.
    var recordingEar: CGFloat { ear + 16 }
    /// Each ear of the agents' pill: for one its icon or its dot, as any glyph; for several half of them, an icon with its dot each.
    func agentEar(_ count: Int) -> CGFloat {
        guard count > 1 else { return ear }
        let glyph = Self.agentGlyph(notch.height), each = CGFloat((count + 1) / 2)
        return ear - (notch.height - 8) + (each * Self.agentPair(glyph) + (each - 1) * Self.agentGap).rounded(.up)
    }
    /// What the agents outside another pill add to each side of it.
    func agentWing(_ count: Int) -> CGFloat {
        let glyph = Self.agentGlyph(notch.height)
        return switch count {
        case ...0: 0
        case 1: glyph + Self.agentGap
        default: CGFloat((count + 1) / 2) * (Self.agentPair(glyph) + Self.agentGap)
        }
    }
    /// The same island without them.
    var withoutAgents: IslandLayout {
        guard agentsBeside != 0 else { return self }
        var layout = self
        layout.agentsBeside = 0
        return layout
    }
    static func agentGlyph(_ notchHeight: CGFloat) -> CGFloat { ((notchHeight - 8) * 0.84).rounded() }
    static func agentPair(_ glyph: CGFloat) -> CGFloat { glyph + agentDotGap + agentDot }
    static let agentDot: CGFloat = 7
    static let agentDotGap: CGFloat = 3
    static let agentGap: CGFloat = 7

    /// The recording card under the notch (`RecordingCard`): the time and Stop on one row.
    static let recordingCardDetailHeight: CGFloat = 58
    static let recordingCardMinimumWidth: CGFloat = 320
    /// An agent's notice: its title and its button on one row.
    static let noticeWidth: CGFloat = 420

    /// Width of each ear beside the notch in compact and banner: as narrow as the
    /// glyph allows — the compact shoulder (6), the glyph's outer inset (4), the
    /// glyph itself (notch height − 2 × 4) and the clearance from the notch (4).
    var ear: CGFloat { notch.height + 6 }

    /// Visible island size, without the overdraw.
    func size(for p: IslandPresentation) -> CGSize {
        switch p {
        case .idle:
            return notch
        case .compact(let activity) where agentsBeside > 0 && activity.hasAgentsBeside:
            // What goes on keeps its own pill, the agents outside it.
            let alone = withoutAgents.size(for: p)
            return CGSize(width: alone.width + 2 * agentWing(agentsBeside), height: alone.height)
        case .compact(.recording):
            return CGSize(width: notch.width + 2 * recordingEar, height: notch.height)
        case .compact(.nowPlaying):
            // The cover and the bars keep their size: wider, they move out with the ears' ends.
            return CGSize(width: notch.width + 2 * (ear * nowPlayingWidth).rounded(), height: notch.height)
        case .compact(.agents(let count)):
            return CGSize(width: notch.width + 2 * agentEar(count), height: notch.height)
        case .compact:
            // Never taller than the notch: a taller pill reads as a window stuck to the screen.
            return CGSize(width: notch.width + 2 * ear, height: notch.height)
        case .banner(.airPods) where Self.coversAirPodsCard:
            return CGSize(width: SystemVolumeCard.Kind.airPods.size.width + 2 * Self.coveringShoulder,
                          height: notch.height + Self.airPodsCoveringDetailHeight)
        case .banner(.airPods):
            // Large enough to lie over macOS's own AirPods card (about 300 × 60 pt under the
            // notch, in a 352 × 148 window with its shadow), which the island covers.
            return CGSize(width: max(notch.width + 2 * ear, Self.airPodsBannerWidth),
                          height: notch.height + Self.airPodsDetailHeight)
        case .banner(.displays(let count)):
            // The screens' bar, centred under the notch: each segment a symbol and a short name.
            let bar = CGFloat(max(count, 2)) * Self.displaySegmentWidth + 2 * Self.displayBarInset
            let widest = screen == .zero ? CGFloat.greatestFiniteMagnitude : screen.width - 2 * Self.settingsSideMargin
            return CGSize(width: min(max(notch.width + 2 * ear, Self.bannerMinimumWidth, bar.rounded()), widest),
                          height: notch.height + Self.displayDetailHeight)
        case .banner(.trackTitle):
            // The Now Playing pill, a little lower and wider: its title in one row under it.
            let pill = size(for: .compact(.nowPlaying))
            let widest = screen == .zero ? CGFloat.greatestFiniteMagnitude : screen.width - 2 * Self.settingsSideMargin
            return CGSize(width: min((pill.width + 2 * trackTitleWidening).rounded(), widest),
                          height: notch.height + trackTitleRow)
        case .banner(.agentRequest), .expanded(.agent):
            return CGSize(width: max(notch.width + 2 * recordingEar, AgentCardMetrics.width), height: notch.height + agentCardHeight)
        case .banner(.agentNotice):
            return CGSize(width: max(notch.width + 2 * recordingEar, Self.noticeWidth), height: notch.height + Self.recordingCardDetailHeight)
        case .banner:
            return CGSize(
                width: max(notch.width + 2 * ear, Self.bannerMinimumWidth),
                height: notch.height + Self.bannerDetailHeight
            )
        case .expanded(.recording):
            return CGSize(width: max(notch.width + 2 * recordingEar, Self.recordingCardMinimumWidth),
                          height: notch.height + Self.recordingCardDetailHeight)
        case .expanded(.whatsNew):
            // As high as its rows.
            return CGSize(width: (largePageWidth * Self.whatsNewWidthShare).rounded(),
                          height: (notch.height + Self.whatsNewAround + ReleaseNotes.cardsHeight(rows: whatsNewRows)).rounded())
        case .expanded(.shelf) where shelfPreview:
            let panel = panelSize
            return CGSize(width: panel.width, height: panel.height + Self.shelfPreviewGap + shelfPreviewHeight + liveStripHeight)
        case .expanded:
            let panel = panelSize
            return CGSize(width: panel.width, height: panel.height + liveStripHeight)
        }
    }

    /// How wide a page that takes most of the screen is: on a known MacBook (`DisplayProfile`) the share
    /// of the screen it takes on the reference Mac (1180 of 1280 pt).
    private var largePageWidth: CGFloat {
        let screen = screen == .zero ? Self.fallbackScreen : screen
        let maximum = Self.settingsMaximum.width * (settingsFillsLikeReference ? max(1, screen.width / Self.referenceScreen.width) : 1)
        return min(max(screen.width - 2 * Self.settingsSideMargin, Self.settingsMinimum.width), maximum).rounded()
    }

    /// The island's outline in a presentation: its size and radii.
    func outline(for p: IslandPresentation) -> IslandOutline {
        IslandOutline(size: size(for: p), bottomRadius: bottomRadius(for: p), shoulderRadius: shoulderRadius(for: p),
                      shoulderDrop: Self.liesOnSystemCard(p) ? notch.height : 0)
    }

    /// Lies on macOS's own card, in its outline.
    static func liesOnSystemCard(_ p: IslandPresentation) -> Bool {
        switch p {
        case .banner(.airPods): coversAirPodsCard
        default: false
        }
    }

    func bottomRadius(for p: IslandPresentation) -> CGFloat {
        switch p {
        case .idle: min(8, notch.height / 2)
        case .compact: notch.height / 2
        case .banner(.airPods) where Self.coversAirPodsCard: SystemVolumeCard.Kind.airPods.radius
        // Round as the pill's ends, scaled with its title.
        case .banner(.trackTitle): (min(notch.height, trackTitleRow) * 0.7).rounded()
        case .banner, .expanded(.recording), .expanded(.agent): 24
        // The widgets' corners (`WidgetMetrics.cornerRadius`) and the page's inset under them, so
        // the board's bottom corners are concentric with the panel's and as round as every widget's.
        case .expanded: 28 * factor
        }
    }

    /// Radius of the concave fillet where the island meets the top bezel.
    func shoulderRadius(for p: IslandPresentation) -> CGFloat {
        switch p {
        case .idle: 0
        case .compact: 6
        case .banner(.airPods) where Self.coversAirPodsCard: Self.coveringShoulder
        case .banner, .expanded(.recording): 8
        case .expanded: 10
        }
    }
}
