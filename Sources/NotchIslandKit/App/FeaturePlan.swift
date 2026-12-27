import Foundation

/// What preferences, permissions and system state currently ask of the long-running features.
///
/// `AppModel` snapshots this whenever one of its inputs changes and applies only the difference
/// (`actions(from:to:)`), so a preference write that does not affect a feature never restarts it —
/// the legacy app re-applied every module on every slider tick.
nonisolated struct FeatureState: Sendable, Equatable {
    var nowPlaying = false
    /// Browser and video-app playback on top of Music and Spotify.
    var webMedia = false
    var dragMonitor = false
    var suspended = false
    /// Watch for full-screen windows: for hiding during full-screen video, and for keeping the
    /// menu bar from sliding down at the notch in any full-screen app.
    var fullscreenMonitor = false
    /// Some full-screen window is on the notch screen.
    var fullscreenPresent = false
    /// The playing video is in full screen on the notch screen and the island steps aside.
    var hidden = false
    /// The liquid runs out to macOS's AirPods card.
    var liquidAirPods = false
    /// Window Anchor runs: the preference is on and Accessibility is trusted. Off, it has no
    /// monitors or observers at all.
    var anchor = false
    /// A window dragged to the notch is anchored.
    var anchorDrag = false
    /// The anchored window is left alone: asleep or locked, a full-screen space, no notch screen.
    var anchorPaused = false
    /// Everything stopped: the state before `start()` and after `stop()`.
    static let off = FeatureState()

    init() {}

    init(
        showNowPlaying: Bool,
        showWebMedia: Bool = true,
        accessibilityTrusted: Bool,
        shelfEnabled: Bool,
        suspended: Bool,
        hideInFullscreen: Bool = false,
        fullscreenActive: Bool = false,
        fullscreenPresent: Bool = false,
        liquidAirPods: Bool = false,
        anchorEnabled: Bool = false,
        anchorByDrag: Bool = false,
        anchorPaused: Bool = false,
        anchorAway: Bool = false
    ) {
        nowPlaying = showNowPlaying
        webMedia = showNowPlaying && showWebMedia
        fullscreenMonitor = true
        self.fullscreenPresent = fullscreenPresent && !suspended
        hidden = hideInFullscreen && fullscreenActive && !suspended
        dragMonitor = shelfEnabled
        self.suspended = suspended
        self.liquidAirPods = liquidAirPods
        anchor = anchorEnabled && accessibilityTrusted
        anchorDrag = anchor && anchorByDrag
        self.anchorPaused = anchor && (anchorPaused || anchorAway || suspended)
    }

    /// The side effects that move the features from `applied` (nil = never) to `new`, in the order they must run.
    static func actions(from applied: FeatureState?, to new: FeatureState) -> [FeatureAction] {
        let old = applied ?? .off
        var actions: [FeatureAction] = []

        if new.nowPlaying != old.nowPlaying {
            actions.append(new.nowPlaying ? .startMedia : .stopMedia)
        }
        if new.webMedia != old.webMedia {
            actions.append(.setWebMedia(new.webMedia))
        }

        if new.dragMonitor != old.dragMonitor {
            actions.append(new.dragMonitor ? .startDragMonitor : .stopDragMonitor)
        }

        if new.suspended != old.suspended {
            actions.append(.setSuspended(new.suspended))
        }

        if new.fullscreenMonitor != old.fullscreenMonitor {
            actions.append(.setFullscreenMonitor(new.fullscreenMonitor))
        }
        if new.hidden != old.hidden {
            actions.append(.setHidden(new.hidden))
        }
        if new.fullscreenPresent != old.fullscreenPresent {
            actions.append(.setFullscreenPresent(new.fullscreenPresent))
        }
        // A card's liquid turned on: its frames ahead of the first flow (at launch `AppModel.start`
        // works them out once the launch has settled).
        if applied != nil, new.liquidAirPods && !old.liquidAirPods {
            actions.append(.prewarmLiquid)
        }
        // The anchor starts before its parts are set and stops after they are cleared.
        if new.anchor && !old.anchor { actions.append(.setAnchor(true)) }
        if new.anchorPaused != old.anchorPaused { actions.append(.setAnchorPaused(new.anchorPaused)) }
        if new.anchorDrag != old.anchorDrag { actions.append(.setAnchorDrag(new.anchorDrag)) }
        if !new.anchor && old.anchor { actions.append(.setAnchor(false)) }
        return actions
    }
}

nonisolated enum FeatureAction: Sendable, Equatable {
    case startMedia, stopMedia
    case setWebMedia(Bool)
    case startDragMonitor, stopDragMonitor
    case setSuspended(Bool)
    case setFullscreenMonitor(Bool)
    case setHidden(Bool)
    case setFullscreenPresent(Bool)
    case prewarmLiquid
    case setAnchor(Bool)
    case setAnchorDrag(Bool)
    case setAnchorPaused(Bool)
}
