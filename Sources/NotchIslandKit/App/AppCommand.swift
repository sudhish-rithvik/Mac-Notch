import Foundation

/// Fake state for screenshots and visual verification. Kept in release builds on purpose: it is how
/// the island is checked without waiting for a charger, a timer or a track change.
nonisolated enum DemoCommand: Sendable, Equatable {
    case media, charging, unplug, low, timerDone, drop, shelf, reset
    /// The shelf's preview of its file at this index (as Space on it); nil closes it.
    case shelfPreview(Int?)
    /// Two fingers swiped sideways over the open panel, without the trackpad (`demo/pageswipe?dir=next|back`,
    /// `&short=1` stops before the page turns).
    case pageSwipe(next: Bool, turns: Bool)
    /// Pointer over / away from the island, without moving the real pointer.
    case hover(Bool)
    /// The power source the island follows (`demo/power?source=battery|charger|real`), for
    /// measuring a switch without unplugging.
    case power(Bool?)
    /// Nobody at the Mac or back (`demo/away?on=1|0`), as a locked session does for Settings, without
    /// hiding the island.
    case away(Bool)
    /// The AirPods-connected banner with sample batteries.
    case airPods
    /// What plays left out of the island, the music going on (`demo/quiet?on=1|0`).
    case quiet(Bool)
    /// Made-up coding agents (`demo/agent?state=working|several|command|edit|long|tool|question|plan|queue|done|failed|needs`);
    /// nil: gone again (`on=0`). What is pressed on them goes nowhere.
    case agent(AgentDemo?)
    /// The notice a monitor plugged in brings (`demo/displays`), with the screens connected now.
    case displays
    /// A demo track of this title starts playing, as a new track does (`demo/track?title=…`).
    case track(String)
    /// Listen Again offers a sample song (`demo/lastplayed`), or the one kept again (`?on=0`).
    case lastPlayed(Bool)
    /// The card for the AirPods' noise control changing (`demo/airpodsmode?mode=anc|transparency|adaptive|off`).
    case airPodsMode(AirPodsListeningMode)
    /// Switches the island's surface style, as the Settings cards do (animated).
    case surface(IslandGlassStyle)
    /// Holds every island spring this long after its start (nil: runs them again), so single frames
    /// of a transition can be compared.
    case freeze(TimeInterval?)
    /// The opening's curve being tried (`demo/opencurve?name=easeOut`, `OpenCurve`; no name: the shipped one).
    case openCurve(OpenCurve)
    /// The banner and landing outline of a window dragged to the notch (`demo/anchortarget[?on=0]`).
    case anchorTarget(Bool)
    /// The island as while the screen is recorded, without recording (`demo/recording[?on=0]`).
    case recording(Bool)
    /// The newest recording's thumbnail in the screen's corner (`demo/recordingthumbnail`).
    case recordingThumbnail
    /// Voice to Text with these words, without the microphone (`demo/voice?text=…&state=listening|done`, `?on=0`).
    case voice(String?, listening: Bool)
}

/// Everything the app can be asked to do from outside the island: the menu bar menu and the
/// `notchisland://` URL scheme. An agent app has no window to click, so the scheme is also what makes
/// it scriptable (Shortcuts, `open`, tests).
nonisolated enum AppCommand: Sendable, Equatable {
    case open(ExpandedPage?), close, togglePin
    case media(MediaCommand)
    case startTimer(minutes: Double), cancelTimer, startStopwatch
    /// The island's screen, as General ▸ Displays sets it (`display?on=auto|macbook|monitor`).
    case islandScreen(IslandScreenChoice)
    /// Window Anchor: the window in front goes under the notch (`anchor/front`); the held one is
    /// let go (`anchor/release`).
    case anchorFrontWindow, releaseAnchoredWindow
    /// Starts or stops recording the screen (`record`), as the Screen Recording widget does.
    case toggleRecording
    /// What this version brought, in the notch (`whatsnew`), as after an update.
    case showWhatsNew
    /// The same on a topic's cards (`whatsnew/details?topic=new|performance|fixed|known`), as from More Details.
    case showWhatsNewDetails(ReleaseNotes.Section)
    case demo(DemoCommand)

    /// For testing and measuring (`demo/…`): a URL with one of these is
    /// ignored but on the developer's Mac (`ni2.diagnostics.reference`) and in debug builds.
    var isDeveloperOnly: Bool {
        switch self {
        case .demo: true
        default: false
        }
    }

    static let scheme = "notchisland"
    /// `timer` without `minutes`.
    static let defaultTimerMinutes: Double = 5
    /// Upper bound for URL-started timers (24 h); anything longer is almost certainly a typo.
    static let maximumTimerMinutes: Double = 24 * 60

    /// Parses `notchisland://<route>[?query]`.
    ///
    /// Routes and parameter names are case-insensitive; both `notchisland://media/next` and
    /// `notchisland:media/next` work. Unknown routes and malformed parameters return nil (so the
    /// caller can log them) instead of guessing.
    ///
    ///     open[?page=home|shelf|timer|battery|calendar]   close   pin
    ///     media/play|pause|toggle|next|previous
    ///     timer[?minutes=N]   timer/cancel   stopwatch   whatsnew[/details?topic=…]
    ///     display?on=auto|macbook|monitor   record   anchor/front   anchor/release
    ///     demo/media|charging|unplug|low|timerdone|drop|shelf|shelfpreview[?index=]|pageswipe[?dir=next|back&short=1]|reset
    ///     demo/hover[?inside=1|0]   demo/surface?style=smoked|black|fade   demo/airpods   demo/agent[?state=…]
    ///     demo/voice[?text=…]   demo/freeze[?t=seconds]   demo/anchortarget[?on=0]
    static func parse(_ url: URL) -> AppCommand? {
        guard url.scheme?.lowercased() == scheme,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return nil }

        var segments: [String] = []
        if let host = components.host, !host.isEmpty { segments.append(host) }
        segments += components.path.split(separator: "/").map(String.init)
        let route = segments.map { $0.lowercased() }.joined(separator: "/")

        var query: [String: String] = [:]
        for item in components.queryItems ?? [] where query[item.name.lowercased()] == nil {
            query[item.name.lowercased()] = item.value ?? ""
        }

        switch route {
        case "open":
            guard let page = query["page"] else { return .open(nil) }
            // A page of the user's is named by its UUID as stored (capitals): as given first.
            return (ExpandedPage(rawValue: page) ?? ExpandedPage(rawValue: page.lowercased())).map { .open($0) }
        case "close": return .close
        case "pin": return .togglePin
        case "anchor/front": return .anchorFrontWindow
        case "anchor/release": return .releaseAnchoredWindow
        case "demo/anchortarget": return .demo(.anchorTarget(query["on"] != "0"))
        case "demo/recording": return .demo(.recording(query["on"] != "0"))
        case "demo/recordingthumbnail": return .demo(.recordingThumbnail)
        case "demo/voice": return .demo(.voice(query["on"] == "0" ? nil : query["text"] ?? "", listening: query["state"] == "listening"))
        case "record": return .toggleRecording

        case "media/play": return .media(.play)
        case "media/pause": return .media(.pause)
        case "media/toggle": return .media(.togglePlayPause)
        case "media/next": return .media(.next)
        case "media/previous": return .media(.previous)

        case "timer":
            guard let raw = query["minutes"] else { return .startTimer(minutes: defaultTimerMinutes) }
            guard let minutes = Double(raw), minutes > 0, minutes <= maximumTimerMinutes else { return nil }
            return .startTimer(minutes: minutes)
        case "timer/cancel": return .cancelTimer
        case "stopwatch": return .startStopwatch
        case "whatsnew": return .showWhatsNew
        case "whatsnew/details": return .showWhatsNewDetails(query["topic"].flatMap(ReleaseNotes.Section.init) ?? .new)

        case "demo/media": return .demo(.media)
        case "demo/charging": return .demo(.charging)
        case "demo/unplug": return .demo(.unplug)
        case "demo/low": return .demo(.low)
        case "demo/timerdone": return .demo(.timerDone)
        case "demo/drop": return .demo(.drop)
        case "demo/shelf": return .demo(.shelf)
        case "demo/shelfpreview": return .demo(.shelfPreview(query["index"].flatMap { Int($0) }))
        case "demo/pageswipe": return .demo(.pageSwipe(next: query["dir"] != "back", turns: query["short"] != "1"))
        case "demo/reset": return .demo(.reset)
        case "demo/hover":
            switch query["inside"]?.lowercased() {
            case nil, "1", "true": return .demo(.hover(true))
            case "0", "false": return .demo(.hover(false))
            default: return nil
            }
        case "demo/power":
            switch query["source"]?.lowercased() {
            case "battery": return .demo(.power(true))
            case "charger": return .demo(.power(false))
            case "real", nil: return .demo(.power(nil))
            default: return nil
            }
        case "demo/away": return .demo(.away(query["on"] != "0"))
        case "demo/airpods": return .demo(.airPods)
        case "demo/displays": return .demo(.displays)
        case "demo/agent":
            guard query["on"] != "0" else { return .demo(.agent(nil)) }
            return AgentDemo(rawValue: query["state"] ?? "command").map { .demo(.agent($0)) }
        case "demo/track": return .demo(.track(query["title"].flatMap { $0.isEmpty ? nil : $0 } ?? "Island Lights"))
        case "demo/lastplayed": return .demo(.lastPlayed(query["on"] != "0"))
        case "demo/quiet": return .demo(.quiet(query["on"] != "0"))
        case "display":
            switch query["on"] {
            case "auto": return .islandScreen(.automatic)
            case "macbook", "builtin": return .islandScreen(.builtIn)
            case "monitor", "external": return .islandScreen(.external(nil))
            default: return nil
            }
        case "demo/airpodsmode":
            let modes: [String: AirPodsListeningMode] = ["anc": .noiseCancellation, "transparency": .transparency,
                                                         "adaptive": .adaptive, "off": .off]
            return modes[query["mode"]?.lowercased() ?? "anc"].map { .demo(.airPodsMode($0)) }
        case "demo/surface":
            return query["style"].flatMap { IslandGlassStyle(rawValue: $0.lowercased()) }.map { .demo(.surface($0)) }
        case "demo/opencurve":
            guard let name = query["name"], !name.isEmpty else { return .demo(.openCurve(.standard)) }
            return OpenCurve(rawValue: name).map { .demo(.openCurve($0)) }
        case "demo/freeze":
            guard let raw = query["t"] else { return .demo(.freeze(nil)) }
            guard let time = TimeInterval(raw), time >= 0 else { return nil }
            return .demo(.freeze(time))

        default: return nil
        }
    }
}
