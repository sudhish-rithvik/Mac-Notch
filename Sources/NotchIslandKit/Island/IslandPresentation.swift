import Foundation

// The island's vocabulary.
//
// A presentation names the *kind* of thing on screen and nothing else. Data —
// a volume level, a track title, a battery percentage — lives in the feature
// stores and is read by the views directly. That split is what keeps a volume
// key press from being a state transition: the level changes, the presentation
// does not, so the window is not re-staged and no spring restarts.

nonisolated enum PowerEvent: Sendable, Equatable {
    /// The charger was plugged in.
    case connected
    /// The charger was removed.
    case disconnected
    /// Reached full charge while plugged in.
    case charged
    /// Crossed one of the low thresholds downward while on battery.
    case low(threshold: Int)
}

nonisolated enum BannerKind: Sendable, Equatable {
    case power(PowerEvent)
    case timerFinished
    /// A file drag is in progress somewhere on screen.
    case dropTarget
    /// A window is being dragged to the notch: letting go there anchors it.
    case anchorTarget
    /// Headphones connected: their picture, name and batteries.
    case airPods(AirPodsInfo)
    /// A display was connected: a bar of the screens (this many) to pick the island's.
    case displays(Int)
    /// A new track (a song, a video) started: the pill drops a little lower and wider, its title in
    /// one line under the notch, in the cover's colour (`TrackTitleBanner`).
    case trackTitle
    /// A coding agent waits for a permission (`AgentCenter`): all of what it asks, Deny and Allow.
    case agentRequest
    /// A coding agent is done, has failed, or waits for the user where it runs.
    case agentNotice
}

nonisolated enum CompactActivity: Sendable, Equatable {
    case timer
    case stopwatch
    case nowPlaying
    /// The screen is being recorded (`ScreenRecorder`): a red line round the notch, the time in one
    /// ear and a red dot in the other.
    case recording
    /// Coding agents alone (`AgentCenter.marks`): one app's icon in one ear and its dot in the other, or this many of them, icon and
    /// dot each, on both sides. Whatever else goes on stands at the notch itself, with them outside it (`IslandLayout.agentsBeside`).
    case agents(Int)
    /// Files wait on the shelf (Settings ▸ General ▸ Shelf ▸ Show count): a tray in one ear, how
    /// many in the other. Below every other activity.
    case shelf

    var hasAgentsBeside: Bool { if case .agents = self { false } else { true } }
}

nonisolated extension IslandPresentation {
    /// Coding agents stand outside what it shows (`IslandLayout.agentsBeside`).
    var hasAgentsBeside: Bool {
        switch self {
        case .compact(let activity): activity.hasAgentsBeside
        case .banner(.trackTitle): true
        default: false
        }
    }
}

/// A page of the panel: home, the shelf, the timer, the battery, the calendar, the keyboard and trackpad. Named by a string.
nonisolated struct ExpandedPage: RawRepresentable, Sendable, Hashable, Codable, CaseIterable, Identifiable {
    let rawValue: String

    init?(rawValue: String) {
        if rawValue == "stats" { self = .battery; return }
        guard Self.allCases.contains(where: { $0.rawValue == rawValue }) else { return nil }
        self.rawValue = rawValue
    }

    private init(own name: String) { rawValue = name }

    static let home = ExpandedPage(own: "home")
    static let shelf = ExpandedPage(own: "shelf")
    static let timer = ExpandedPage(own: "timer")
    /// The battery's charge over the day, its health and the adapter (only on a Mac with a battery).
    static let battery = ExpandedPage(own: "battery")
    /// Month calendar and upcoming meetings from the Mac's synced accounts.
    static let calendar = ExpandedPage(own: "calendar")
    /// The MacBook's own keyboard and trackpad, each with a switch that turns it off (`BuiltInInput`).
    static let input = ExpandedPage(own: "input")
    /// While the screen is recorded, what the pointer over the notch opens instead of the panel: the
    /// time and Stop (`RecordingCard`). Never in the picker, never stored.
    static let recording = ExpandedPage(own: "recording")
    /// While a coding agent waits for a permission, what the pointer over the notch opens (`AgentCard`). Never in the picker,
    /// never stored.
    static let agent = ExpandedPage(own: "agent")

    /// What this version brought, shown once after an update (`WhatsNewPage`): the panel's size,
    /// under its top bar. Never in the picker, never stored.
    static let whatsNew = ExpandedPage(own: "whatsNew")

    /// The cards the pointer opens over an ongoing notice instead of the panel.
    var isNoticeCard: Bool { self == .recording || self == .agent }

    /// What is going on stands under it (`LiveStrip`): the panel's own pages, not what only takes its place.
    var hasLiveStrip: Bool { isBoard || self == .shelf }

    /// The island's own pages, in the panel's order.
    static let allCases: [ExpandedPage] = [.home, .shelf, .timer, .battery, .calendar, .input]

    /// Drawn as a board of widgets the user arranges: home, the timer's, the battery's and the calendar's
    /// (the shelf is its own).
    var isBoard: Bool { self != .shelf && self != .whatsNew && !isNoticeCard }

    var id: String { rawValue }

    init(from decoder: any Decoder) throws {
        let name = try decoder.singleValueContainer().decode(String.self)
        guard let page = ExpandedPage(rawValue: name) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown page \(name)"))
        }
        self = page
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(rawValue)
    }

    var title: String {
        switch self {
        case .home: "Home"
        case .shelf: "Shelf"
        case .timer: "Timer"
        case .battery: "Stats"
        case .calendar: "Calendar"
        case .input: "Keyboard & Trackpad"
        case .recording: "Recording"
        case .agent: "Coding Agent"
        case .whatsNew: "What's New"
        default: "Page"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .shelf: "tray"
        case .timer: "timer"
        case .battery: "chart.bar.xaxis"
        case .calendar: "calendar"
        case .input: "keyboard"
        case .recording: "record.circle"
        case .agent: "apple.terminal"
        case .whatsNew: "sparkles"
        default: "square.grid.2x2"
        }
    }
}

nonisolated enum IslandPresentation: Sendable, Equatable {
    /// Nothing to show: the notch is just the notch.
    case idle
    /// An ongoing activity hugging the notch, never taller than it.
    case compact(CompactActivity)
    /// A transient notice that drops just below the notch.
    case banner(BannerKind)
    /// The full panel the user asked for.
    case expanded(ExpandedPage)

    var isIdle: Bool { self == .idle }

    var isBanner: Bool {
        if case .banner = self { return true }
        return false
    }

    /// Hugs the notch at its height: the compact pill.
    var isPillShaped: Bool {
        if case .compact = self { return true }
        return false
    }

    var isExpanded: Bool {
        if case .expanded = self { return true }
        return false
    }

    /// The panel with one of its pages (not a notice card shown in its place).
    var showsPanel: Bool {
        if case .expanded(let page) = self { !page.isNoticeCard } else { false }
    }

    /// Open by the user and large. Keeps the band guard's strip up and ends with the close spring.
    var isOpen: Bool { isExpanded }

    /// Grows out of the notch as the iPhone's island does (`IslandRevealMotion`): everything the island shows.
    var growsFromNotch: Bool { !isIdle }

    /// Whether the move from `from` to `to` grows out of the notch (true), draws back into it
    /// (false), or neither (nil): its content scaled with the outline, blurred, with the bounce.
    /// Opening the panel from a pill or a banner grows too, closing it to
    /// one draws back; between two pills or banners the island morphs.
    static func notchGrowth(from: IslandPresentation, to: IslandPresentation) -> Bool? {
        if (!from.isOpen && to.isOpen) || (!from.growsFromNotch && to.growsFromNotch) { return true }
        if (from.isOpen && !to.isOpen) || (from.growsFromNotch && !to.growsFromNotch) { return false }
        return nil
    }

    /// Identity for content transitions. Changes with the kind of content on
    /// screen, never with the data inside it.
    var contentKey: String {
        switch self {
        case .idle:
            "idle"
        case .compact(let activity):
            "compact.\(activity)"
        case .banner(.power):
            "banner.power"
        case .banner(.timerFinished):
            "banner.timerFinished"
        case .banner(.dropTarget):
            "banner.dropTarget"
        case .banner(.anchorTarget):
            "banner.anchorTarget"
        case .banner(.airPods):
            "banner.airPods"
        case .banner(.displays):
            "banner.displays"
        case .banner(.trackTitle):
            "banner.trackTitle"
        case .banner(.agentRequest):
            "banner.agentRequest"
        case .banner(.agentNotice):
            "banner.agentNotice"
        case .expanded(let page):
            "expanded.\(page.rawValue)"
        }
    }
}
