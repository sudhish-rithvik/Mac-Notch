import AppKit
import Observation

/// The composition root: owns every store, controller and system service, and wires them together.
///
/// It holds no feature logic. Its jobs are (1) forwarding feature events to banners, haptics and
/// sounds, (2) starting and stopping features when preferences, permissions or system state
/// change, and (3) translating `AppCommand`s into intents on the stores.
@Observable final class AppModel {
    /// Created on first access (from `NotchIslandApp.init`, on the main actor). Creating it starts
    /// nothing; `start()` does, once the app has finished launching.
    static let shared = AppModel()

    /// Stands in for the notch while no screen exists, so views and layout always have a size.
    nonisolated static let fallbackNotchSize = CGSize(width: 180, height: 32)

    let preferences: Preferences
    let island = IslandModel()
    let banners = BannerCenter()
    let media = MediaController()
    /// Music's own song-change notification, off while the island shows new titles.
    private let musicNotifications = MusicNotifications()
    let power = PowerMonitor()
    /// The battery's details, read only while shown.
    let battery = BatteryCenter()
    let airPods = AirPodsMonitor()
    let listeningModes = AirPodsListeningModeWatch()
    let stats = SystemStatsMonitor()
    /// The chip's temperature (Chip Temperature), read only while shown.
    let thermals = ThermalMonitor()
    /// The Screen Recording widget's recorder; the island shows it while it records.
    let recorder = ScreenRecorder()
    /// The saved movie in the screen's corner, as macOS shows its own recordings.
    @ObservationIgnored let recordingThumbnail = RecordingThumbnail()
    let shelf = ShelfStore()
    let timers = TimerStore()
    let fullscreen = FullscreenMonitor()
    /// Home's Voice to Text.
    let voice = VoiceToText()
    /// The MacBook's own keyboard and trackpad, switched off and on.
    let input: BuiltInInput
    /// Coding agents: at work, done, or waiting for a permission (Settings ▸ AI Live Activities).
    let agents = AgentCenter()
    /// The screens connected, and the notice a monitor plugged in brings.
    let displays = DisplayCenter()
    /// `demo/quiet`: what plays goes on, unseen, so the island rests (for checking the rest with
    /// the user's music on). Not stored.
    var demoQuietsMedia = false
    let permissions = PermissionCenter()
    /// The first launch asks for the permissions, one after the other.
    let permissionRound = PermissionRound()
    let activity = SystemActivity()
    let haptics: Haptics
    let launchAtLogin = LaunchAtLogin()

    /// Geometry of the screen the island lives on; nil while no screen exists (clamshell with no
    /// display, or the moment between two display configurations).
    private(set) var metrics: NotchMetrics?

    /// Recomputed from `metrics` and the preferences that size the island (scale, Siri's window,
    /// the panel) — at the size of the page the island shows (`size(of:)`); the window controller
    /// observes it to re-stage the panel when any changes, a page of another size too.
    var layout: IslandLayout {
        var layout = layout(for: island.page)
        if agents.cardHeight > 0 { layout.agentCardHeight = agents.cardHeight }
        layout.liveRows = liveItems.count
        layout.agentsBeside = agentsBeside
        layout.shelfPreview = island.page == .shelf && shelf.preview != nil
        return layout
    }

    /// What is going on, as the panel's strip shows it (`IslandController.updateLiveItems`).
    var liveItems: [LiveItem] = []
    /// How many agents stand outside what goes on beside the notch; kept apart from the agents, whose every word would lay out the island again.
    var agentsBeside = 0

    /// The island as `page` has it. (All are as large.)
    func layout(for page: ExpandedPage) -> IslandLayout {
        IslandLayout(notch: metrics?.notchSize ?? Self.fallbackNotchSize, scale: preferences.scale,
                     screen: metrics?.screenFrame.size ?? .zero,
                     nowPlayingWidth: CGFloat(preferences.nowPlayingWidth),
                     trackTitleSize: CGFloat(preferences.trackTitleSize),
                     trackTitleDetailed: preferences.trackTitleStyle == .details,
                     whatsNewRows: whatsNewRows, panel: FixedIslandLayout.panel,
                     display: DisplayProfile.factor(for: metrics),
                     settingsFillsLikeReference: DisplayProfile.isKnown(metrics))
    }

    /// The panel's pages on this Mac with these settings: the shelf while it is on, the battery page
    /// only with a battery (`open?page=` and Spotlight ask for the others in vain).
    var availablePages: [ExpandedPage] {
        ExpandedPage.allCases.filter { page in
            switch page {
            case .shelf: preferences.shelfEnabled
            default: true
            }
        }
    }

    /// Window Anchor: another app's window held under the notch.
    let anchor = WindowAnchor()
    /// A window is held under the notch: the top bar shows its release button.
    var isWindowAnchored: Bool { anchor.isAnchored }

    /// The page the panel shows: the one chosen, or home once that one is gone (the shelf switched
    /// off while it was the page).
    var panelPage: ExpandedPage {
        island.page == .whatsNew || availablePages.contains(island.page) ? island.page : .home
    }

    /// Created at the end of `init` (it needs `self`) and never replaced, hence not observed.
    @ObservationIgnored private(set) var controller: IslandController!

    @ObservationIgnored private let dragMonitor = DragSessionMonitor()
    @ObservationIgnored private let demo = DemoDirector()
    /// `demo/away`: Settings told nobody is at the Mac (or that someone is back).
    func simulateAway(_ away: Bool) {
        windowController?.userAway(away)
    }

    @ObservationIgnored private var windowController: IslandWindowController?

    @ObservationIgnored private var isRunning = false
    @ObservationIgnored private var hasStartedController = false
    @ObservationIgnored private var isFollowingTransitions = false
    /// Commands that arrive before `start()`: a URL that launches the app is delivered before
    /// `applicationDidFinishLaunching`.
    @ObservationIgnored private(set) var pendingCommands: [AppCommand] = []

    /// The feature state last applied; nil while stopped.
    @ObservationIgnored private var appliedFeatures: FeatureState?
    /// Bumped by `stop()` so a re-arm that was already queued by the observation loop dies.
    @ObservationIgnored private var featureGeneration = 0
    /// True between a forwarded `externalDragBegan()` and its `externalDragEnded()`, so the two
    /// always pair up even if the shelf is switched off or a drag-out flag flips mid-drag.
    @ObservationIgnored private var isForwardingDrag = false
    /// The AirPods' card that runs out to macOS's own when that one is not under the notch.
    @ObservationIgnored private(set) lazy var liquidCard = LiquidCard(model: self)

    init(preferences: Preferences = Preferences(), input: BuiltInInput = BuiltInInput()) {
        self.preferences = preferences
        self.input = input
        haptics = Haptics(preferences: preferences)
        controller = IslandController(model: self)
        recorder.onStop = { [weak self] in self?.controller.recordingStopped() }
        recorder.onStart = { [weak self] in self?.recordingThumbnail.dismiss(animated: false) }
        recorder.onSaved = { [weak self] url, display in self?.recordingThumbnail.show(url, display: display) }
        wireFeatureEvents()
    }

    // MARK: Lifecycle

    /// Starts every service. Idempotent. Works without a screen: the menu bar and Settings stay
    /// usable and the window controller anchors the island once a display appears.
    func start() {
        guard !isRunning else { return }
        isRunning = true
        Log.app.notice("start")
        PerfTrace.install()

        haptics.start()
        permissions.start()
        // Before the features: what they would ask for by themselves waits for its turn.
        startPermissionRound()
        battery.start(power: power)
        input.start()
        activity.onEdge = { [weak self] in self?.input.activityChanged($0) }
        activity.start()
        power.start()
        airPods.start()
        displays.onConnected = { [weak self] _ in self?.displayConnected() }
        displays.start()
        voice.hooks.askToAllow = { [weak self] in self?.permissions.promptOrOpenAccessibilitySettings() }
        agents.start(self)
        shelf.pruneMissingInBackground()
        shelf.clearLeftMadeFilesInBackground()
        startShelfClearing()
        // The window controller must exist before the island controller applies its first
        // presentation, because it stages the panel in `willTransition`.
        let window = windowController ?? IslandWindowController(model: self)
        windowController = window
        window.start()
        if !hasStartedController {
            hasStartedController = true
            controller.start()
        }
        followTransitions()
        observeFeatures()
        let queued = pendingCommands
        pendingCommands.removeAll()
        queued.forEach(perform)
    }

    // MARK: Shelf

    @ObservationIgnored private var shelfClearingTimer: Timer?

    /// Files past the shelf's time go: looked at every ten minutes (with two minutes' leeway, riding along with other
    /// wake-ups), only while such a time is set.
    private func startShelfClearing() {
        shelfClearingTimer?.invalidate()
        guard preferences.shelfClearing.lifetime != nil else { return }
        let timer = Timer(timeInterval: 600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.clearExpiredShelfFiles() }
        }
        timer.tolerance = 120
        RunLoop.main.add(timer, forMode: .common)
        shelfClearingTimer = timer
        clearExpiredShelfFiles()
    }

    func clearExpiredShelfFiles() {
        guard !shelf.items.isEmpty else { return }
        shelf.removeExpired(lifetime: preferences.shelfClearing.lifetime)
    }

    /// Stops every service and removes every observer. Idempotent.
    func stop() {
        guard isRunning else { return }
        isRunning = false
        featureGeneration += 1
        Log.app.notice("stop")

        demo.cancel()
        haptics.stop()
        FeatureState.actions(from: appliedFeatures, to: .off).forEach(run)
        appliedFeatures = nil
        musicNotifications.stop()
        shelfClearingTimer?.invalidate()
        shelfClearingTimer = nil
        power.stop()
        displays.stop()
        voice.stop()
        agents.stop()
        airPods.stop()
        listeningModes.stop()
        activity.stop()
        input.stop()
        permissionRound.stop()
        permissions.stop()
        windowController?.stop()
    }

    // MARK: Intents

    func perform(_ command: AppCommand) {
        guard isRunning else {
            pendingCommands.append(command)
            return
        }
        Log.app.info("command: \(String(describing: command), privacy: .public)")
        switch command {
        case .open(let page):
            // An explicit request (menu or URL). Without the pointer the island controller closes
            // it again after a while unless the user moves in.
            controller.expand(page: page, pinned: false, userInitiated: true)
        case .close:
            controller.collapse()
        case .togglePin:
            controller.togglePinned()
        case .media(let mediaCommand):
            // With Now Playing off every media source is stopped; a command would have no target.
            guard preferences.showNowPlaying else {
                Log.media.info("ignored \(String(describing: mediaCommand), privacy: .public): Now Playing is off")
                return
            }
            media.send(mediaCommand)
        case .startTimer(let minutes):
            timers.start(minutes: minutes)
        case .cancelTimer:
            timers.cancel()
        case .startStopwatch:
            timers.startStopwatch()
        case .showWhatsNew:
            controller.showWhatsNew()
        case .showWhatsNewDetails(let section):
            whatsNewSection = section
            whatsNewDetails = true
            controller.showWhatsNew()
        case .islandScreen(let choice):
            preferences.islandScreen = choice
        case .anchorFrontWindow:
            // Asking for it says the user wants it: the permission it needs is asked for.
            if preferences.anchorEnabled, !permissions.accessibilityTrusted { permissions.promptOrOpenAccessibilitySettings() }
            anchor.anchorFront()
        case .releaseAnchoredWindow:
            anchor.release()
        case .toggleRecording:
            recorder.toggle(display: metrics?.displayID)
        case .demo(let demoCommand):
            demo.run(demoCommand, model: self)
        }
    }

    /// The style the island is drawn in: the user's, except in Low Power Mode, where it is plain
    /// black — no glass sampling its backdrop, no fade gradient (the user asked for it).
    var effectiveGlassStyle: IslandGlassStyle {
        activity.isLowPowerMode ? .black : preferences.glassStyle
    }

    /// The topic What's New shows: its window fits that topic's rows.
    var whatsNewSection = ReleaseNotes.Section.new
    /// What's New shows its cards (More Details); false: its highlights, as it opens.
    var whatsNewDetails = false

    /// The rows What's New's window is as high as: the highlights', or the topic's.
    private var whatsNewRows: Int {
        let notes = ReleaseNotes.current
        return whatsNewDetails || notes.highlights.isEmpty ? notes.rows(whatsNewSection) : ReleaseNotes.highlightRows
    }

    /// Files on the shelf, for the closed notch.
    var shelfCount: Int { shelf.items.count }

    /// Window Anchor can run: the preference is on and Accessibility is trusted.
    var canAnchorWindows: Bool { appliedFeatures?.anchor ?? false }

    /// The notch screen for the anchor, in the window server's coordinates (y down from the top of
    /// the primary display).
    private var anchorScreen: AnchorScreen? {
        guard let metrics, let screen = notchScreen, let primary = NSScreen.screens.first else { return nil }
        let frame = CGRect(x: metrics.screenFrame.minX, y: primary.frame.maxY - metrics.screenFrame.maxY,
                           width: metrics.screenFrame.width, height: metrics.screenFrame.height)
        // The menu bar (a pixel taller than the notch's safe area on this Mac); the safe area where
        // the bar hides itself.
        let band = max(screen.safeAreaInsets.top, screen.frame.maxY - screen.visibleFrame.maxY)
        return AnchorScreen(frame: frame, band: band, notch: metrics.notchSize)
    }

    /// Called by the window controller whenever it (re)anchors the island.
    func updateMetrics(_ metrics: NotchMetrics?) {
        guard metrics != self.metrics else { return }
        self.metrics = metrics
        if let metrics {
            Log.window.notice("anchored on display \(metrics.displayID, privacy: .public), notch \(metrics.notchSize.width, privacy: .public)×\(metrics.notchSize.height, privacy: .public) physical: \(metrics.isPhysical, privacy: .public)")
        } else {
            Log.window.notice("no screen")
        }
        // The full-screen check needs the notch screen; at launch it may run before it is known.
        fullscreen.refresh()
        controller.notchGeometryChanged()
    }

    /// A feature that is on cannot work for want of Accessibility.
    var permissionsNeedAttention: Bool {
        preferences.anchorEnabled && !permissions.accessibilityTrusted
    }

    /// The first launch: what is on and needs a permission asks for it now, one after the other. (The first
    /// launch is noted here.)
    private func startPermissionRound() {
        permissionRound.hooks.isNeeded = { [weak self] kind in
            guard let self else { return false }
            let prefs = self.preferences
            return switch kind {
            case .systemAudio: prefs.showNowPlaying && (prefs.musicBars == .followMusic || prefs.musicBarsOnPower == .followMusic)
            case .accessibility: self.permissionsNeedAttention || prefs.agents.apps
            }
        }
        permissionRound.hooks.ask = { [weak self] kind in
            switch kind {
            case .systemAudio: PermissionProbe.requestSystemAudio()
            case .accessibility: self?.permissions.requestAccessibility()
            }
        }
        permissionRound.hooks.openSwitch = { [weak self] kind in
            if kind == .accessibility { self?.permissions.openAccessibilitySettings() } else { kind.openSettings() }
        }
        permissionRound.hooks.isFullScreen = { [weak self] in !(self?.fullscreen.fullscreenApps.isEmpty ?? true) }
        permissionRound.hooks.answered = { [weak self] kind in
            switch kind {
            case .systemAudio: AudioSpectrumTap.shared.allowed()
            case .accessibility: self?.permissions.refresh()
            }
        }
        let isNew = UserDefaults.standard.object(forKey: Self.firstLaunchKey) == nil
        if isNew { UserDefaults.standard.set(Date(), forKey: Self.firstLaunchKey) }
        permissionRound.start(isNew: isNew)
    }

    /// When this Mac first ran the app (the name it was first stored under).
    nonisolated static let firstLaunchKey = "ni2.diagnostics.firstLaunch"

    // MARK: Wiring

    private func wireFeatureEvents() {
        power.onEvent = { [weak self] event in self?.powerEvent(event) }
        airPods.onConnect = { [weak self] info in self?.airPodsConnected(info) }
        airPods.onOutputsChanged = { [weak self] outputs in self?.listeningModes.follow(outputs) }
        listeningModes.onChange = { [weak self] name, mode in self?.airPodsModeChanged(name: name, to: mode) }
        airPods.systemCard = { [weak self] in self?.preferences.airPodsSystemCard ?? .cover }
        airPods.onUpdate = { [weak self] info in self?.airPodsUpdated(info) }
        timers.onFinished = { [weak self] in self?.timerFinished() }
        media.onTrackChange = { [weak self] in self?.trackChanged() }
        dragMonitor.onDragBegan = { [weak self] in self?.externalDragBegan() }
        dragMonitor.onDragEnded = { [weak self] in self?.externalDragEnded() }
        anchor.screen = { [weak self] in self?.anchorScreen }
        anchor.onTargeted = { [weak self] targeted in self?.controller.setAnchorTargeted(targeted) }
        anchor.size = { [weak self] screen in
            (self?.preferences.anchorSize ?? AnchorSizePreference()).size(on: screen)
        }
    }

    private func powerEvent(_ event: PowerEvent) {
        // Passive: nothing appears by itself over a full-screen video (the banner would also count
        // down invisibly and pop out stale afterwards).
        guard preferences.showPowerAlerts, appliedFeatures?.hidden != true else { return }
        banners.post(.power(event), duration: preferences.powerDuration)
        haptics.play(.alert)
    }

    func airPodsConnected(_ info: AirPodsInfo) {
        // Passive, like a power notice: nothing appears by itself over a full-screen video — but
        // macOS's own card does, and covering it is hiding it, not showing something more.
        guard preferences.showAirPods,
              appliedFeatures?.hidden != true || preferences.airPodsSystemCard == .cover else { return }
        // Covering macOS's card away from the notch: the liquid runs to it.
        if preferences.airPodsSystemCard == .cover,
           liquidCard.airPodsConnected(info, duration: preferences.airPodsDuration, flows: preferences.liquidAirPods) {
            haptics.play(.alert)
            return
        }
        banners.post(.airPods(info), duration: preferences.airPodsDuration)
        haptics.play(.alert)
    }

    /// The AirPods' noise control changed: macOS shows its card, the island covers it as it does the
    /// connection card (the same settings: shown or not, over macOS's card, flowing out, how long).
    func airPodsModeChanged(name: String, to mode: AirPodsListeningMode) {
        // The batteries last read at once (macOS's card shows them too), fresher ones after.
        var info = airPods.lastInfo[name] ?? AirPodsInfo(name: name, model: .init(name: name, productID: nil))
        info.listeningMode = mode
        airPodsConnected(info)
        Task { [weak self] in
            guard var fresh = await AirPodsMonitor.readInfo(named: name), let self else { return }
            self.airPods.remember(fresh)
            fresh.listeningMode = mode
            self.airPodsUpdated(fresh)
        }
    }

    /// Fresher batteries: only into the card still up for these headphones.
    private func airPodsUpdated(_ info: AirPodsInfo) {
        guard !liquidCard.airPodsUpdated(info), case .airPods(let shown)? = banners.current, shown.name == info.name,
              shown.listeningMode == info.listeningMode, shown != info else { return }
        banners.post(.airPods(info), duration: preferences.airPodsDuration)
    }

    /// A new song or video: its title under the notch (Music ▸ New Song). A notice nobody
    /// asked for: it buries no other banner, waits for no open island, and stays away over a
    /// full-screen video.
    private func trackChanged() {
        guard !activity.isSuspended else { return }
        guard preferences.showNowPlaying, preferences.trackTitle, !demoQuietsMedia,
              appliedFeatures?.hidden != true, !island.presentation.isOpen else { return }
        // New Track ▸ "Browser videos too" off: YouTube and other web media change quietly.
        if !preferences.trackTitleBrowsers, SystemPlayers.isBrowser(media.item?.bundleIdentifier) { return }
        banners.post(.trackTitle, duration: preferences.trackTitleDuration, preempting: false)
    }

    private func timerFinished() {
        banners.post(.timerFinished, duration: IslandController.finishedTimerBanner)
        if preferences.timerSound {
            NSSound(named: "Glass")?.play()
        }
        haptics.play(.alert)
    }

    private func externalDragBegan() {
        // A drag that started on one of our own shelf tiles is not a drop candidate.
        guard preferences.shelfEnabled, !shelf.isDraggingOut, !isForwardingDrag else { return }
        isForwardingDrag = true
        controller.externalDragBegan()
    }

    private func externalDragEnded() {
        guard isForwardingDrag else { return }
        isForwardingDrag = false
        controller.externalDragEnded()
    }

    /// Told of every change of the island's, after the island layer's own. (Opening and closing are felt
    /// by `IslandController.presentationChanged` alone: played here too, one opening was asked for twice.)
    private func followTransitions() {
        guard !isFollowingTransitions else { return }
        isFollowingTransitions = true
        let previous = island.didTransition
        island.didTransition = { [weak self] from, to in
            previous?(from, to)
            self?.agents.islandChanged()
        }
    }

    // MARK: Feature observation

    private func currentFeatureState() -> FeatureState {
        FeatureState(
            showNowPlaying: preferences.showNowPlaying,
            showWebMedia: preferences.showWebMedia,
            accessibilityTrusted: permissions.accessibilityTrusted,
            shelfEnabled: preferences.shelfEnabled,
            suspended: activity.isSuspended,
            hideInFullscreen: preferences.hideInFullscreen,
            fullscreenActive: isPlayingVideoFullscreen,
            fullscreenPresent: needsMenuBarGuard,
            liquidAirPods: preferences.liquidAirPods,
            anchorEnabled: preferences.anchorEnabled,
            anchorByDrag: preferences.anchorByDrag,
            anchorPaused: metrics == nil,
            anchorAway: !fullscreen.fullscreenApps.isEmpty
        )
    }

    /// Re-arming observation loop. Tracking covers only the properties `currentFeatureState()`
    /// reads, so hover-delay or size slider drags never wake it; when it does fire, only the
    /// difference to the applied state is acted on.
    private func observeFeatures() {
        let generation = featureGeneration
        let (state, quietsMusic) = withObservationTracking {
            (currentFeatureState(),
             preferences.showNowPlaying && preferences.trackTitle && preferences.trackTitleQuietsMusic)
        } onChange: { [weak self] in
            // Fires in willSet on the mutating thread; the hop lands after the new value is set.
            Task { @MainActor [weak self] in
                guard let self, self.isRunning, self.featureGeneration == generation else { return }
                self.observeFeatures()
            }
        }
        musicNotifications.apply(quiet: quietsMusic)
        let actions = FeatureState.actions(from: appliedFeatures, to: state)
        appliedFeatures = state
        guard !actions.isEmpty else { return }
        Log.app.notice("features: \(String(describing: actions), privacy: .public)")
        actions.forEach(run)
    }

    /// Hidden for a video playing in full screen, straight from the inputs (see `FeatureState.hidden`).
    var hidesForFullscreenVideo: Bool {
        preferences.hideInFullscreen && isPlayingVideoFullscreen && !activity.isSuspended
    }

    /// A video fills the notch's screen. The agents have no icons over it (asked for, Dec 26); beside a browser's window in full screen or a
    /// music app's they do, though the music steps aside for both.
    var isVideoFillingScreen: Bool {
        guard preferences.hideInFullscreen, !activity.isSuspended else { return false }
        return FullscreenMonitor.isVideo(fullscreen.fullscreenApps.subtracting(fullscreen.passing), withToolbar: fullscreen.toolbarApps,
                                         player: hidesForFullscreenVideo ? media.item?.bundleIdentifier : nil)
    }

    /// A full-screen app is on the notch screen, whose physical notch is where the pointer goes, and
    /// the menu bar hides in full screen (System Settings ▸ Control Center ▸ "Automatically hide and
    /// show the menu bar"; with it always shown there is nothing to keep hidden).
    private var needsMenuBarGuard: Bool {
        !fullscreen.fullscreenApps.isEmpty && (metrics?.isPhysical ?? false)
            && !UserDefaults.standard.bool(forKey: "AppleMenuBarVisibleInFullscreen")
    }

    /// The app playing the current media (playing, or paused a moment ago) has a full-screen window:
    /// a video watched in full screen. A full-screen app that is not the player never counts, nor one the user only passes on the way to
    /// another Space.
    private var isPlayingVideoFullscreen: Bool {
        guard media.isActive, let player = media.item?.bundleIdentifier else { return false }
        return fullscreen.fullscreenApps.contains(player) && !fullscreen.passing.contains(player)
    }

    // MARK: Displays

    /// A monitor was plugged in beside another screen: the notice to pick the island's screen, on
    /// the screen the island is on (after it has moved there, if the choice is "Monitor").
    func displayConnected() {
        guard preferences.displayNotice else { return }
        showDisplaysNotice()
    }

    /// The displays notice (also `demo/displays`), for as long as General ▸ Displays says.
    func showDisplaysNotice() {
        let count = displayChoices(includesAutomatic: false).count
        guard count > 1 else { return }
        banners.post(.displays(count), duration: preferences.displayNoticeDuration)
    }

    /// The screens a bar offers (`IslandScreenPicker.choices`). A Mac with a battery is a MacBook:
    /// its own screen is offered also while it is closed.
    func displayChoices(includesAutomatic: Bool) -> [IslandScreenChoice] {
        IslandScreenPicker.choices(screens: displays.screens, current: preferences.islandScreen,
                                          hasBuiltIn: power.hasBattery, includesAutomatic: includesAutomatic)
    }

    /// The screen the island is on now, as the notice's bar names it.
    var currentScreenChoice: IslandScreenChoice {
        guard let id = metrics?.displayID, let screen = displays.screens.first(where: { $0.metrics.displayID == id }) else {
            return preferences.islandScreen
        }
        return screen.choice
    }

    /// The screen the island lives on.
    var notchScreen: NSScreen? {
        guard let id = metrics?.displayID else { return nil }
        return NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
        }
    }

    private func run(_ action: FeatureAction) {
        switch action {
        case .startMedia: media.start()
        case .stopMedia: media.stop()
        case .setWebMedia(let enabled): media.setWebMediaEnabled(enabled)
        case .startDragMonitor: dragMonitor.start()
        case .stopDragMonitor:
            dragMonitor.stop()
            externalDragEnded()
        case .setSuspended(let suspended):
            if suspended { voice.stop() }
            windowController?.setSuspended(suspended)
            media.setSuspended(suspended)
            if !suspended { agents.returned() }
        case .setFullscreenMonitor(let enabled):
            if enabled {
                fullscreen.screen = { [weak self] in self?.notchScreen }
                fullscreen.start()
            } else {
                fullscreen.stop()
            }
        case .setHidden(let hidden):
            // Media keeps running: it is what tells us when the video stops playing.
            controller.setHidden(hidden)
            if !hidden { agents.returned() }
        case .setFullscreenPresent(let present):
            controller.setFullscreenPresent(present)
            // Where macOS's card comes up depends on it: its frames, if not worked out yet.
            liquidCard.prewarm()
        case .prewarmLiquid: liquidCard.prewarm()
        case .setAnchor(let enabled):
            anchor.setEnabled(enabled)
            setAnchorQuitWatch(enabled)
        case .setAnchorDrag(let enabled): anchor.setDragEnabled(enabled)
        case .setAnchorPaused(let paused):
            anchor.setPaused(paused)
        }
    }

    @ObservationIgnored private var anchorQuitToken: (any NSObjectProtocol)?

    /// An app quitting takes its anchored window with it (watched only while the anchor runs).
    private func setAnchorQuitWatch(_ enabled: Bool) {
        let center = NSWorkspace.shared.notificationCenter
        if let anchorQuitToken { center.removeObserver(anchorQuitToken) }
        anchorQuitToken = nil
        guard enabled else { return }
        anchorQuitToken = center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let pid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
            MainActor.assumeIsolated {
                if let pid { self?.anchor.applicationTerminated(pid) }
            }
        }
    }
}
