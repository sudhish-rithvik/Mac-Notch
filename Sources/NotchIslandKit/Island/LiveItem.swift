import SwiftUI

/// Something going on that stands under the open panel's widgets (`LiveStrip`), a row each: a recording, an agent's question,
/// a call about to start, an update, agents at work. What it says and what its button does, as plain values.
struct LiveItem: Equatable, Identifiable {
    enum Kind: Equatable { case recording, question, meeting, update, done, agent }

    var id: String
    var kind: Kind
    var symbol: String
    var color: Color
    /// An agent's: its own icon in the symbol's place, and beside the title how it stands.
    var brand: AgentBrand?
    var state: AgentSession.State?
    var title: String
    var text: String
    /// Counted up after the text, by the text itself.
    var since: Date?
    /// How many more there is no row for, said last.
    var more = 0
    /// The button at the row's end; nil: none (an update under way).
    var action: String?
    var help = ""
    /// ✕ before it.
    var isClosable = false

    /// At most this many rows; what comes after them is counted on the last.
    nonisolated static let most = 4

    static func fitted(_ items: [LiveItem]) -> [LiveItem] {
        guard items.count > most else { return items }
        var shown = Array(items.prefix(most))
        shown[most - 1].more = items.count - most
        return shown
    }
}

extension LiveItem {
    /// An agent's: what it is about, whose and where it is, and what it said last (`AgentSettings`).
    init(_ session: AgentSession, _ shows: AgentSettings, canOpen: Bool) {
        let said = (shows.showsSaid ? session.said : nil) ?? (session.state == .working ? "" : AgentStyle.name(session.state))
        self.init(id: "agent " + session.id, kind: .agent, symbol: "", color: AgentStyle.color(session.state), brand: session.brand, state: session.state,
                  title: session.title ?? "\(session.asker) · \(session.project)",
                  text: [session.place(withMachine: shows.showsMachine), said].filter { !$0.isEmpty }.joined(separator: " · "),
                  since: session.state == .working ? session.since : nil, action: session.host == nil && !canOpen ? nil : "arrow.up.forward",
                  help: session.host.map { String(localized: "Open \($0.name)") } ?? "", isClosable: session.state.isOver)
    }
}

extension AppModel {
    /// What is going on now, the most pressing first (the pill's own order). A timer and what plays are not among them: they
    /// have their widgets.
    var currentLiveItems: [LiveItem] {
        // A picture has only what was made up for it.
        guard !isPictureScene else { return pictureActivity == .agentRows ? AgentDemo.rows.map { LiveItem($0, preferences.agents, canOpen: true) } : [] }
        var items: [LiveItem] = []
        if recorder.isRecording {
            items.append(LiveItem(id: "recording", kind: .recording, symbol: "record.circle", color: RecordingStyle.red, title: String(localized: "Recording the screen"),
                                  text: "", since: recorder.startedAt, action: "stop.fill", help: String(localized: "Stop recording")))
        }
        if let request = agents.request {
            let more = agents.requests.count - 1
            let of = agents.session(of: request)?.title ?? request.project
            let place = request.asker == of ? request.asker : "\(request.asker) · \(of)"
            items.append(LiveItem(id: "question", kind: .question, symbol: "hand.raised.fill", color: AgentStyle.waiting, brand: agents.brand(of: request), state: .asks, title: request.title,
                                  text: more > 0 ? place + " · " + String(localized: "\(more) more") : place,
                                  action: "chevron.right", help: String(localized: "See what it asks")))
        }
        if let notice = meetings.ongoing {
            let call = notice.event.call
            items.append(LiveItem(id: "meeting", kind: .meeting, symbol: call == nil ? "calendar" : "video.fill", color: MeetingStyle.color(notice.event),
                                  title: MeetingStyle.title(notice.event), text: "\(notice.timeLeft) · \(notice.detail)",
                                  action: call == nil ? "calendar" : "video.fill",
                                  help: call.map { String(localized: "Join in \($0.service.title)") } ?? String(localized: "Show in Calendar"), isClosable: true))
        }
        if let release = updater.notice {
            let progress = UpdateCard.progress(updater.state)
            items.append(LiveItem(id: "update", kind: .update, symbol: "arrow.down.circle.fill", color: UpdateStyle.green, title: String(localized: "Update available"),
                                  text: progress ?? "Mac-Notch \(release.version)", action: progress == nil ? "arrow.down" : nil,
                                  help: String(localized: "Install the new version"), isClosable: progress == nil))
        }
        // One done stands there itself; else (nobody can be seen coming to it) what it had to say, until the panel is closed.
        if let notice = agents.pending, !agents.sessions.contains(where: { $0.id == notice.session.id }) {
            items.append(LiveItem(id: "done", kind: .done, symbol: "", color: AgentStyle.color(AgentNoticeBanner.state(notice.kind)), brand: notice.session.brand, state: AgentNoticeBanner.state(notice.kind),
                                  title: AgentNoticeBanner.title(notice), text: AgentNoticeBanner.detail(notice),
                                  action: notice.host == nil && !agents.isDemo ? nil : "arrow.up.forward", help: notice.host.map { String(localized: "Open \($0.name)") } ?? ""))
        }
        if agents.isDemo || preferences.agents.showsRows {
            // One whose question can be seen here is told of above.
            let asking = Set(agents.requests.map(\.session))
            for session in agents.sessions.filter({ !asking.contains($0.id) }).enumerated().sorted(by: { ($0.element.state.rank, $0.offset) < ($1.element.state.rank, $1.offset) }).map(\.element) {
                items.append(LiveItem(session, preferences.agents, canOpen: agents.isDemo))
            }
        }
        return LiveItem.fitted(items)
    }

    /// The row's button.
    func act(on item: LiveItem) {
        haptics.play(.tick)
        switch item.kind {
        case .recording: recorder.stop()
        case .question: controller.showAgentQuestion()
        case .meeting:
            guard let event = meetings.ongoing?.event else { return }
            if event.call != nil { meetings.join(event) } else { showInCalendar(event) }
        case .update:
            switch updater.state {
            // Signed differently, or to be installed by hand: About explains it.
            case .differentSigner, .manual: controller.openSettings(pane: .about)
            default: updater.installFromNotice()
            }
        case .done: if let notice = agents.pending { agents.open(notice) }
        case .agent: if let session = agents.sessions.first(where: { "agent " + $0.id == item.id }) { agents.open(session) }
        }
    }

    /// A click on the row beside its buttons: where there is more to see. Never what stops or installs something.
    func look(at item: LiveItem) {
        switch item.kind {
        case .recording, .update: break
        case .meeting: if let event = meetings.ongoing?.event { showInCalendar(event) }
        case .question, .done, .agent: if item.action != nil { act(on: item) }
        }
    }

    /// ✕.
    func close(_ item: LiveItem) {
        haptics.play(.tick)
        switch item.kind {
        case .meeting: if let event = meetings.ongoing?.event { meetings.close(event) }
        case .update: updater.dismissNotice()
        case .agent: agents.seen(String(item.id.dropFirst("agent ".count)))
        default: break
        }
    }

    private func showInCalendar(_ event: CalendarEvent) {
        guard !meetings.isDemo else { return }
        MeetingStyle.showInCalendar(event)
        controller.collapse()
    }
}
