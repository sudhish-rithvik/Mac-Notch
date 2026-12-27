import Foundation

/// Everything that decides what the island shows, as plain values.
///
/// The controller fills this from the stores; the resolver turns it into a
/// presentation. Keeping the decision a pure function of one value means the
/// priority order is readable in one place and testable without AppKit.
nonisolated struct IslandInputs: Sendable, Equatable {
    /// What plays is in full screen: nothing shows by itself (no pill, no notice) but the agents' icons, unless it is
    /// a video that fills the screen (`agentShown`), their notices and what an app asks. What the user opens — pointer,
    /// click, file drag onto the notch — still opens.
    var isHidden: Bool = false
    var wantsExpanded: Bool = false
    var page: ExpandedPage = .home
    var banner: BannerKind? = nil
    var isDragInProgress: Bool = false
    /// A window dragged under the notch can be let go there (Window Anchor).
    var isAnchorTargeted: Bool = false
    /// Running, paused, or finished-but-unacknowledged.
    var countdownActive: Bool = false
    /// Running, or paused with time on the clock.
    var stopwatchActive: Bool = false
    /// `MediaController.isActive`, already gated by the Now Playing preference.
    var nowPlayingActive: Bool = false
    /// The screen is being recorded (`ScreenRecorder`).
    var recordingActive: Bool = false
    /// While recording, the panel was asked for (a page by name, or from the
    /// card): it opens instead of the card.
    var wantsPanelWhileRecording: Bool = false
    /// A coding agent waits for an answer; agents have their icons beside the notch: at work, waiting, or done and not looked at yet, none
    /// of them in the app its user is in (`AgentCenter.marks`), and none over a video (`AppModel.isVideoFillingScreen`).
    var agentWaiting: Bool = false
    var agentShown: Bool = false
    /// How many of them stand beside the notch.
    var agentPlaces: Int = 1
    /// They stand outside whatever else goes on, not in its place (`AgentSettings.besideMusic`).
    var agentsStandBeside: Bool = false
    /// The question was asked for from the panel (`LiveStrip`): its card in the panel's place.
    var wantsQuestion: Bool = false
    /// Files wait on the shelf and its count is to show in the closed notch.
    var shelfCountActive: Bool = false
}

nonisolated enum IslandResolver {
    /// Highest priority wins. What the user asked for beats what the system
    /// wants to say; a drag in flight beats a notice, because the drop banner
    /// is only useful while the drag lasts; ongoing activities come last since
    /// they are always there to fall back to.
    static func resolve(_ i: IslandInputs) -> IslandPresentation {
        // The panel, what is going on under its widgets (`LiveStrip`). Only an agent's question has a card of
        // its own: all of it is to be read before it is allowed.
        if i.wantsExpanded {
            if i.agentWaiting, i.wantsQuestion { return .expanded(.agent) }
            if !i.wantsPanelWhileRecording, let card = i.noticeCard { return .expanded(card) }
            return .expanded(i.page)
        }
        if i.isHidden {
            // Only the direct answer to something the user just did gets through, and the agents (asked for, Dec 26).
            if let banner = i.banner, banner.showsWhileHidden { return .banner(banner) }
            return i.agentShown ? .compact(.agents(i.agentPlaces)) : .idle
        }
        if i.isDragInProgress { return .banner(.dropTarget) }
        if i.isAnchorTargeted { return .banner(.anchorTarget) }
        if let banner = i.banner { return .banner(banner) }
        if i.recordingActive { return .compact(.recording) }
        // Its work stands still until it is answered (outside what goes on it is seen all the same).
        if i.agentWaiting, i.agentShown, !i.agentsStandBeside { return .compact(.agents(i.agentPlaces)) }
        if i.countdownActive { return .compact(.timer) }
        if i.stopwatchActive { return .compact(.stopwatch) }
        if i.nowPlayingActive { return .compact(.nowPlaying) }
        // For hours, perhaps: what else goes on keeps its place, a question and the end of the work come over it.
        if i.agentShown { return .compact(.agents(i.agentPlaces)) }
        if i.shelfCountActive { return .compact(.shelf) }
        return .idle
    }
}

nonisolated extension IslandInputs {
    /// The card the pointer opens instead of the panel: an agent's question, when it is what stands beside the notch.
    var noticeCard: ExpandedPage? { agentWaiting && !recordingActive ? .agent : nil }
}
