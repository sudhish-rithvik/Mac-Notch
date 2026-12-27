import SwiftUI

/// What a version brought, for the page shown in the notch after an update (`WhatsNewPage`): first its
/// highlights in pictures, then its features, performance (with the largest numbers), fixes and what is good
/// to know. Written with each release,
/// with the `whats-new` skill; the page shows only the notes of the version that runs
/// (`AppUpdater.current`).
nonisolated struct ReleaseNotes: Sendable {
    enum Section: String, CaseIterable, Identifiable, Sendable {
        case new, performance, fixed, known

        var id: String { rawValue }

        var title: String {
            switch self {
            case .new: String(localized: "Features")
            case .performance: String(localized: "Performance")
            case .fixed: String(localized: "Fixes")
            case .known: String(localized: "Good to Know")
            }
        }
    }

    /// A large number at the top of Performance (three, one row).
    struct Stat: Identifiable, Sendable {
        var title: String
        var symbol: String
        var tint: Color
        var value: String
        var detail: String

        var id: String { title }
    }

    /// A tile of the first page (`WhatsNewHighlights`): a picture drawn from what it says, and its title.
    struct Highlight: Identifiable, Sendable {
        /// What a `.track` tile shows (`WhatsNewHighlights`).
        enum TrackPicture: Sendable { case looks, hero, coverColor, once, browser, tint, restore }
        /// What an `.island` tile shows (`WhatsNewHighlights`).
        enum IslandPicture: Sendable { case opening, bounce, shelfPreview, swipe, levelCard, animations, buttons }

        /// What a `.widget` tile shows (`WidgetPictureView`).
        enum WidgetPicture: Sendable { case sizes, gallery, titles, textSize, kept, layouts, labels }

        /// What an `.activity` tile shows (`ActivityPictureView`).
        enum ActivityPicture: Sendable, CaseIterable { case join, lyrics, agent, lockScreen, live, icon, nowPlaying }

        /// What a `.notch` tile shows (`NotchPictureView`).
        enum NotchPicture: Sendable, CaseIterable { case agents, rows, choose, spaces, settings, battery, oneTap }

        /// What the tile draws. Only from what is true of the version: its numbers measured, its symbols
        /// those of its cards.
        enum Visual: Sendable {
            /// 0.9.3.1's New Track pictures: the island's real photographs, macOS's own controls and icons.
            case track(TrackPicture)
            /// 0.9.4's pictures: the island's opening as Settings shows it, the app's own controls, and the
            /// island's real photographs.
            case island(IslandPicture)
            /// 0.9.5's pictures: the widgets themselves.
            case widget(WidgetPicture)
            /// 0.9.6's pictures: the notch's new activities, photographed or drawn by the app's own views.
            case activity(ActivityPicture)
            /// 0.9.7's pictures: the agents at the notch, the island standing still, Settings' pages.
            case notch(NotchPicture)
            /// Glossy symbols side by side, the middle one largest.
            case bubbles([Bubble])
            /// A large number in a ring filled to `fraction`, a short line under it.
            case gauge(value: String, unit: String, fraction: Double, tint: Color, note: String = "")
            /// Bars side by side, before and after: each with its value over it and its version under it.
            case bars([Bar])
            /// Small symbols going into one: several things kept as one.
            case flow([Bubble], into: Bubble)
            /// One symbol in the three icon styles of macOS: Clear, Dark and Tinted.
            case iconStyles(String, tint: Color)
            /// One large symbol, smaller ones around it.
            case orbit(Bubble, around: [Bubble])
        }

        struct Bubble: Sendable {
            var symbol: String
            var tint: Color
        }

        struct Bar: Sendable {
            var label: String
            var value: String
            var amount: Double
            var tint: Color
        }

        var title: String
        var visual: Visual
        var caption = ""

        var id: String { title }
    }

    typealias Item = InfoCard

    var version: String
    /// One line under the title of the first page.
    var summary = ""
    /// The first page's tiles: none, or exactly `highlightSlots`; with none it opens on the cards.
    var highlights: [Highlight] = []
    var stats: [Stat] = []
    var new: [Item]
    var performance: [Item] = []
    var fixed: [Item]
    var known: [Item]

    func items(_ section: Section) -> [Item] {
        switch section {
        case .new: new
        case .performance: performance
        case .fixed: fixed
        case .known: known
        }
    }

    /// A row of the page: a large number's card fits, and three lines of text. Four rows (16 cards) are
    /// lower, so the window doesn't take the whole screen: their cards have three lines at most.
    static func rowHeight(rows: Int) -> CGFloat { rows >= 4 ? 132 : 160 }

    /// The cards a topic may have, the only ones that fill their rows: 2×2, 3×2, 4×2, 3×3, 4×3, 4×4. Asked
    /// for: at least 4, at most 15 and `manyMore`, always even and square with the window (`InfoCardGrid`).
    static let allowedCounts: Set<Int> = [4, 6, 8, 9, 12, 16]

    /// The last of 16 cards: a topic says at most 15 things itself.
    static let manyMore = Item(symbol: "ellipsis.circle.fill", tint: .white, title: String(localized: "And many more…"),
                               detail: String(localized: "Smaller changes all over. Look around Settings to find them."))

    /// Two left, one above the title, two below it, then two right.
    static let highlightSlots = 7

    /// The first page is as high as three rows of cards.
    static let highlightRows = 3

    /// Its cards, Performance's large numbers among them.
    func cardCount(_ section: Section) -> Int {
        items(section).count + (section == .performance ? stats.count : 0)
    }

    /// Cards in each of its rows. Performance's numbers are three in a row, the rest under them too.
    func columns(_ section: Section) -> Int {
        if section == .performance, !stats.isEmpty { return 3 }
        return switch cardCount(section) {
        case 4: 2
        case 8, 12, 16: 4
        default: 3
        }
    }

    /// Its rows: the window is as high as they are (`IslandLayout.size(for:)`).
    func rows(_ section: Section) -> Int {
        (cardCount(section) + columns(section) - 1) / columns(section)
    }

    /// `rows` together, with the gaps between them (`InfoRow.spacing`).
    static func cardsHeight(rows: Int) -> CGFloat {
        let rows = CGFloat(rows)
        return rows * rowHeight(rows: Int(rows)) + max(0, rows - 1) * 12
    }

    /// The sections with anything in them.
    var sections: [Section] { Section.allCases.filter { !items($0).isEmpty } }

    static let current = ReleaseNotes(
        version: "0.9.7",
        summary: String(localized: "Your AI agents at a glance, an island that stays put as you swipe, and a clearer Settings."),
        highlights: [
            Highlight(title: String(localized: "Stays put as you swipe"), visual: .notch(.spaces),
                      caption: String(localized: "Go from one desktop or full-screen app to another. The island stays at the notch, and so does Settings.")),
            Highlight(title: String(localized: "What each agent is up to"), visual: .notch(.rows),
                      caption: String(localized: "Open the island to see every chat, what was said last and a button that takes you there.")),
            Highlight(title: String(localized: "All your AI agents at the notch"), visual: .notch(.agents),
                      caption: String(localized: "Claude, ChatGPT, Antigravity, Vibe and T3 Code connect by themselves. A dot shows how each one is.")),
            Highlight(title: String(localized: "Choose your agents"), visual: .notch(.choose),
                      caption: String(localized: "Click one in Settings → AI Live Activities to switch it off or on.")),
            Highlight(title: String(localized: "One click, one tap"), visual: .notch(.oneTap),
                      caption: String(localized: "Every click is felt once, even when you press firmly.")),
            Highlight(title: String(localized: "A clearer Settings"), visual: .notch(.settings),
                      caption: String(localized: "Music and AI agents have pages of their own, with a picture of what each feature does.")),
            Highlight(title: String(localized: "A chart like the iPhone’s"), visual: .notch(.battery),
                      caption: String(localized: "Green bars show the hours on your charger, and hours your Mac slept have bars too.")),
        ],
        new: [
            Item(symbol: "sparkles", tint: .teal, title: String(localized: "Five AI agents"),
                 detail: String(localized: "See Claude Code, Codex in ChatGPT, Antigravity, Vibe and T3 Code at work, in terminals, editors and apps.")),
            Item(symbol: "link", tint: .blue, title: String(localized: "Nothing to connect"),
                 detail: String(localized: "Agents connect by themselves, even one you install later. Click one in Settings to switch it off.")),
            Item(symbol: "circle.lefthalf.filled", tint: .yellow, title: String(localized: "What the dots say"),
                 detail: String(localized: "Gray is at work and yellow waits for you. Green is done, until you open the chat. Red was stopped by an error.")),
            Item(symbol: "music.note", tint: .pink, title: String(localized: "Beside your music"),
                 detail: String(localized: "Your music, timer or call stays next to the notch, with up to four agents’ icons outside it.")),
            Item(symbol: "list.bullet.rectangle.fill", tint: .orange, title: String(localized: "One row per chat"),
                 detail: String(localized: "Up to four chats have a row in the open island. A finished one stays until you’ve looked at it, or click ✕.")),
            Item(symbol: "desktopcomputer", tint: .indigo, title: String(localized: "Other computers"),
                 detail: String(localized: "T3 Code also brings the agents it runs on your other computers. Each row names the model and the computer.")),
            Item(symbol: "eye.slash.fill", tint: .gray, title: String(localized: "Out of your way"),
                 detail: String(localized: "An agent’s icon hides while its app is in front, and none shows over a video in full screen.")),
            Item(symbol: "rectangle.on.rectangle", tint: .cyan, title: String(localized: "Always in its place"),
                 detail: String(localized: "The island used to slide away when you changed desktops. Now it stands still, and so does Settings.")),
            Item(symbol: "music.note.list", tint: .red, title: String(localized: "A page for music"),
                 detail: String(localized: "Now Playing, new songs, lyrics and the music bars are together in Settings → Music.")),
            Item(symbol: "photo.fill", tint: .purple, title: String(localized: "Clearer sections"),
                 detail: String(localized: "Each section starts with its switch and a picture. Turn it off, and it goes gray and folds its options away.")),
            Item(symbol: "chart.bar.fill", tint: .green, title: String(localized: "Battery Chart"),
                 detail: String(localized: "Wider bars in the iPhone’s colors. Hours on the charger are green with a bolt on top, even when the battery is full.")),
            Item(symbol: "accessibility", tint: .blue, title: String(localized: "Accessibility help"),
                 detail: String(localized: "On macOS 27.3, Mac-Notch opens the right list for Accessibility and shows what to click beside it.")),
        ],
        fixed: [
            Item(symbol: "hand.tap.fill", tint: .blue, title: String(localized: "No more double taps"),
                 detail: String(localized: "Closing Settings, pressing a button or dropping something could still be felt twice. Now it’s always one tap.")),
            Item(symbol: "checkmark.circle.fill", tint: .green, title: String(localized: "Done shows as done"),
                 detail: String(localized: "When Claude finished in its own app, the notch often didn’t notice. Now its dot turns green.")),
            Item(symbol: "questionmark.bubble.fill", tint: .yellow, title: String(localized: "Every question counts"),
                 detail: String(localized: "The dot also turns yellow when Claude Code asks you something or shows its plan, not only for permissions.")),
            Item(symbol: "play.rectangle.fill", tint: .pink, title: String(localized: "Music is back at once"),
                 detail: String(localized: "Your music returns the moment you leave a full-screen video. It no longer blinks when you only swipe past one.")),
            Item(symbol: "arrow.triangle.2.circlepath", tint: .teal, title: String(localized: "Agents reconnect"),
                 detail: String(localized: "If a second copy of Mac-Notch took over your agents, they come back by themselves.")),
            Item(symbol: "battery.100percent", tint: .orange, title: String(localized: "100% is easier to read"),
                 detail: String(localized: "A full battery in the top bar has wider digits, with the bolt close behind, as in the menu bar.")),
        ],
        known: [
            Item(symbol: "apple.terminal.fill", tint: .indigo, title: String(localized: "Your agents’ settings"),
                 detail: String(localized: "Mac-Notch adds its hooks to them by itself and keeps a copy of each file. Turn off Show AI agents to take them out.")),
            Item(symbol: "hand.raised.fill", tint: .orange, title: String(localized: "Codex asks you once"),
                 detail: String(localized: "Trust Mac-Notch’s hooks when it asks. You can also type /hooks in Codex, or open Settings → Hooks in ChatGPT.")),
            Item(symbol: "desktopcomputer", tint: .blue, title: String(localized: "T3 Code has to be open"),
                 detail: String(localized: "Agents on other computers show only while T3 Code is open on this Mac. Answer them in T3 Code.")),
            Item(symbol: "cloud.fill", tint: .cyan, title: String(localized: "Not from the cloud"),
                 detail: String(localized: "Chats that run in the cloud can’t be seen, such as tasks Vibe runs at Mistral.")),
            Item(symbol: "gearshape.fill", tint: .gray, title: String(localized: "New places in Settings"),
                 detail: String(localized: "Lyrics moved to Music, and displays to General. The Widgets page is called Customize Look now.")),
            Item(symbol: "slider.horizontal.3", tint: .purple, title: String(localized: "Make it quieter"),
                 detail: String(localized: "Turn off While they work, and agents come to the notch only when they ask something, finish or stop with an error.")),
        ])
}
