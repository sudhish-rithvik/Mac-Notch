import AppKit
import Observation
import SwiftUI

/// Owns the island panel and stages its frame around every transition.
///
/// Staging: before a transition the frame grows to cover both ends (plus
/// `stageMargin` for overshoot); `Motion.settleDuration(for:)` later it shrinks to the
/// resting frame of the target — exactly the notch when idle, so at rest
/// nothing of ours sits over a menu-bar item.
@MainActor final class IslandWindowController {
    private unowned let model: AppModel

    private var panel: IslandPanel?
    private var hostingView: IslandHostingView<IslandWindowRoot>?
    private let probe = StageProbe()
    private var metrics: NotchMetrics?
    /// The layout the current stage was computed with.
    private var stagedLayout: IslandLayout?
    /// Every island rect (global) covered since the last settle. A transition
    /// that interrupts another must keep room for where the island still is,
    /// not only for its new endpoints; nil while resting.
    private var inFlightIslands: CGRect?
    private var isRestagePending = false
    private let settle = DelayedAction()
    private var screenObserver: (any NSObjectProtocol)?
    private var isStarted = false
    private var isSuspended = false
    /// Invalidates observation callbacks registered before the last start/stop.
    private var observationGeneration = 0
    /// Plays the island's outline on the render server while it moves.
    private lazy var outlineMotion = IslandOutlineMotion(model: model)

    init(model: AppModel) {
        self.model = model
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        model.island.willTransition = { [weak self] from, to in
            self?.willTransition(from: from, to: to)
        }
        model.island.didTransition = { [weak self] from, to in
            self?.armSettle()
            self?.keyboardFollows(from: from, to: to)
            // A screen chosen while the island was open: it goes there once it has closed.
            if !to.isOpen, self?.movesWhenClosed == true {
                self?.movesWhenClosed = false
                self?.reanchor()
            }
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.reanchor() }
        }
        observationGeneration += 1
        observeLayout()
        observeScreenChoice()
        observeRestLine()
        reanchor()
    }

    func stop() {
        guard isStarted else { return }
        isStarted = false
        observationGeneration += 1
        model.island.willTransition = nil
        model.island.didTransition = nil
        giveKeyboardBack()
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        settle.cancel()
        inFlightIslands = nil
        panel?.orderOut(nil)
    }

    /// Screens asleep, session locked or system sleeping: nothing is visible, so
    /// the panel leaves the window list entirely and the window server stops
    /// compositing it.
    func setSuspended(_ suspended: Bool) {
        guard suspended != isSuspended else { return }
        isSuspended = suspended
        if suspended {
            giveKeyboardBack()
            panel?.orderOut(nil)
        } else {
            // Displays may have changed while asleep.
            reanchor()
        }
    }

    // Legacy demo callback; there is no Settings window to prepare or retain.
    func userAway(_ away: Bool) {}

    // MARK: Keyboard

    /// The window that was key before the assistant took the keyboard, if it was one of ours
    /// (Settings, Customize); otherwise the keyboard goes back with `NSApp.deactivate()`.
    private weak var previousKeyWindow: NSWindow?
    private var resignObserver: (any NSObjectProtocol)?
    private var outsideClickMonitor: Any?
    /// Esc for Settings (the assistant handles its own: it steps back before it closes).
    private var escapeMonitor: Any?

    /// The assistant has the keyboard exactly while it is on screen.
    private func keyboardFollows(from: IslandPresentation, to: IslandPresentation) {
        if to.takesKeyboard, !from.takesKeyboard {
            takeKeyboard()
        } else if from.takesKeyboard, !to.takesKeyboard {
            giveKeyboardBack()
        }
    }

    /// Makes the island key and the app active, so keystrokes come here. It closes the assistant
    /// when it stops being key or when the user clicks anywhere else.
    private func takeKeyboard() {
        guard let panel, panel.isVisible, !panel.acceptsKeyboard else { return }
        if let key = NSApp.keyWindow, key !== panel { previousKeyWindow = key }
        panel.acceptsKeyboard = true
        panel.makeKey()
        // Key alone is not enough: the window server keeps sending keystrokes to the active app
        // (measured). The user just asked for the assistant (a click, a URL), so the cooperative
        // activation is granted; the app it takes over from gets it back on close (`deactivate`).
        NSApp.activate()
        // Except while the system asks for folder access (the first Files read): its prompt takes
        // the keyboard and the click that answers it, and the assistant waits for the answer.
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: panel, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.model.assistant.isAwaitingFileAccess else { return }
                // Our own popovers, menus and the colour panel take the keyboard for a moment and
                // give it back; only another app's window ends the assistant or Settings. Judged a
                // turn later, once the new key window is known — and while one of our own passing
                // windows is up (a popover opening or closing leaves no key window for a moment,
                // which ended Settings as a colour or a symbol was picked), not at all: the panel
                // takes the keyboard back once they are gone.
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if NSApp.isActive, NSApp.keyWindow != nil { return }
                    if self.hasPassingWindow { self.reclaimKeyboardAfterPassingWindows(); return }
                    self.model.controller.closeKeyboardOverlay()
                }
            }
        }
        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // Only Esc in the panel itself: in a popover it closes the popover first.
            guard event.keyCode == 53, let self, self.model.island.presentation.isSettings,
                  event.window === self.panel || event.window is SettingsWindow else { return event }
            // A popover open over Settings is not key (it took no keystroke yet), so its Esc lands
            // here: it is the popover's, not Settings'.
            if let popover = self.ownWindows(excludingPanel: true).first(where: { String(describing: type(of: $0)).contains("Popover") }) {
                popover.makeKey()
                popover.sendEvent(event)
                return nil
            }
            self.model.controller.closeSettings()
            return nil
        }
        // A global monitor sees clicks in other apps' windows: the clicks outside. Not only those:
        // while the app is not active (Settings opened from the island's gear: the panel never
        // activates it), a click in one of its popovers — a colour's tab, Delete Page… — is reported
        // here too, and so is one that a see-through pixel of the panel let pass. Judged by where it
        // landed: on the island or one of our own windows, it is ours.
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            guard let self, !self.model.assistant.isAwaitingFileAccess,
                  !self.isOverOwnUI(NSEvent.mouseLocation) else { return }
            self.model.controller.closeKeyboardOverlay()
        }
    }

    /// Our visible windows that take clicks (popovers, menus, the colour panel…), the panel too
    /// unless excluded. Overlays that let every click through (the anchor's, the cards') are not.
    private func ownWindows(excludingPanel: Bool) -> [NSWindow] {
        NSApp.windows.filter { window in
            window.isVisible && !window.ignoresMouseEvents && !(excludingPanel && window === panel)
        }
    }

    /// `point` (screen coordinates) is on the island as it is drawn, or on another of our windows.
    private func isOverOwnUI(_ point: NSPoint) -> Bool {
        if let panel, let hostingView, panel.isVisible,
           hostingView.islandRect.contains(panel.convertPoint(fromScreen: point)) {
            return true
        }
        return ownWindows(excludingPanel: true).contains { $0.frame.contains(point) }
    }

    /// One of our own windows that comes and goes over the panel: a popover, a menu, a sheet or an
    /// alert, the colour panel.
    private var hasPassingWindow: Bool {
        NSApp.modalWindow != nil || NSApp.windows.contains { window in
            window !== panel && window.isVisible && Self.isPassing(window)
        }
    }

    /// Not the black over the menu bar in full screen (`BandCoverPanel`): as high as an alert, it is up
    /// for as long as the island is open there, and counted, Siri and Settings that had lost the
    /// keyboard waited for it to go, looking every 300 ms, instead of closing.
    static func isPassing(_ window: NSWindow) -> Bool {
        guard !(window is SettingsWindow), !(window is BandCoverPanel) else { return false }
        let name = String(describing: type(of: window))
        return name.contains("Popover") || name.contains("Menu") || window is NSColorPanel || window.isSheet
            || window.level.rawValue >= NSWindow.Level.modalPanel.rawValue
    }

    /// Gives the panel the keyboard back once our passing windows are gone (it lost it to them), or
    /// ends Settings and the assistant if another app took it meanwhile. Checked a few times a
    /// second, only while such a window is up.
    private func reclaimKeyboardAfterPassingWindows() {
        Task { @MainActor [weak self] in
            while let self, self.panel?.acceptsKeyboard == true {
                try? await Task.sleep(for: .milliseconds(300))
                guard self.panel?.acceptsKeyboard == true else { return }
                if self.hasPassingWindow { continue }
                if NSApp.isActive {
                    if NSApp.keyWindow == nil {
                        if let settings = SettingsWindow.current, settings.isVisible { settings.makeKey() } else { self.panel?.makeKey() }
                    }
                } else {
                    self.model.controller.closeKeyboardOverlay()
                }
                return
            }
        }
    }

    /// After a folder-access prompt: the assistant is still open but no longer key, so keystrokes
    /// would go elsewhere. Takes the keyboard back (the user just answered a prompt it caused).
    func assistantNeedsKeyboard() {
        guard let panel, panel.acceptsKeyboard, model.island.presentation.takesKeyboard, !panel.isKeyWindow else { return }
        panel.makeKey()
        NSApp.activate()
    }

    /// Hands the keyboard back. Clearing `acceptsKeyboard` alone does not resign key (measured).
    private func giveKeyboardBack() {
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        resignObserver = nil
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
        if let escapeMonitor { NSEvent.removeMonitor(escapeMonitor) }
        escapeMonitor = nil
        guard let panel, panel.acceptsKeyboard else { return }
        if panel.isKeyWindow || NSApp.keyWindow is SettingsWindow {
            if let previous = previousKeyWindow, previous.isVisible, previous !== panel {
                previous.makeKey()
            } else {
                NSApp.deactivate()
            }
        }
        panel.acceptsKeyboard = false
        previousKeyWindow = nil
    }

    // MARK: Anchoring

    /// The island goes to another screen when the user picks one (Settings, the displays notice).
    private func observeScreenChoice() {
        let generation = observationGeneration
        withObservationTracking {
            _ = model.preferences.islandScreen
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.isStarted, generation == self.observationGeneration else { return }
                self.observeScreenChoice()
                // Settings (or the panel) open stays where it is, on its window over this screen:
                // the island moves once it has closed.
                if self.model.island.presentation.isOpen {
                    self.movesWhenClosed = true
                } else {
                    self.reanchor()
                }
            }
        }
    }

    /// A screen was chosen while the island was open.
    private var movesWhenClosed = false
    private weak var stageView: IslandStageView?

    /// The line that stands for the island at rest on a screen without a notch: there from the
    /// moment a close begins (the island fades into it), gone as one opens.
    private func updateRestLine(for presentation: IslandPresentation, fades: Bool = false) {
        let line = metrics?.isPhysical == false ? model.preferences.restLine : nil
        stageView?.showRestLine(line, visible: presentation.isIdle, fades: fades)
    }

    /// Settings ▸ General ▸ Displays changes the line: drawn again at once.
    private func observeRestLine() {
        let generation = observationGeneration
        withObservationTracking {
            _ = model.preferences.restLine
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.isStarted, generation == self.observationGeneration else { return }
                self.observeRestLine()
                self.updateRestLine(for: self.model.island.presentation)
            }
        }
    }

    /// Finds the island's screen (the user's choice, `IslandScreenPicker`) and puts the panel there.
    /// With no screen at all the panel stays hidden; the next screen-parameters notification retries.
    private func reanchor() {
        guard isStarted else { return }
        let next = ScreenLocator.preferred(choice: model.preferences.islandScreen)
        if next != metrics || model.metrics != next {
            metrics = next
            model.updateMetrics(next)
            if let next {
                ThriftWatch.setPointerZone(notch: next.notchRect, primaryTop: NSScreen.screens.first?.frame.maxY ?? next.screenFrame.maxY)
            }
        }
        guard let next else {
            panel?.orderOut(nil)
            SettingsWindow.current?.setSuspended(true)
            Log.window.notice("No screen available; island hidden until one appears")
            return
        }
        let panel = ensurePanel()
        let presentation = model.island.presentation
        settle.cancel()
        // What the settle just called off would have done: left on macOS's cards' level, the island
        // lay over open menus and Control Center from then on.
        if !Self.covers(presentation) { panel.level = IslandPanel.restingLevel }
        stageResting(for: presentation)
        updateRestLine(for: presentation)
        // Settings' own window goes along: its page area says where it is only as SwiftUI lays it out,
        // which a screen that moved, or another of the same size, does not ask for.
        if presentation.isSettings { SettingsWindow.current?.follow(next) }
        guard !isSuspended else { return }
        panel.orderFrontOnStage()
        SettingsWindow.current?.setSuspended(false)
        hostingView?.setNeedsPointerRefresh()
        // Given back as the Mac was locked or its screens slept (`setSuspended`): Siri and Settings are
        // still open, and without it neither Esc nor a click elsewhere closed them.
        if presentation.takesKeyboard { takeKeyboard() }
    }

    private func ensurePanel() -> IslandPanel {
        if let panel { return panel }
        let hosting = IslandHostingView(rootView: IslandWindowRoot(model: model, probe: probe))
        hosting.onPointerEntered = { [weak model] in model?.controller.pointerEntered() }
        hosting.onPointerExited = { [weak model] in model?.controller.pointerExited() }
        hosting.onClick = { [weak model] in model?.controller.clicked() }
        hosting.onScroll = { [weak model] event in model?.controller.scrolled(event) ?? false }
        hosting.onDragEntered = { [weak model] in model?.controller.dragEntered() }
        hosting.onDragExited = { [weak model] in model?.controller.dragExited() }
        hosting.onDrop = { [weak model] drop in model?.controller.dropped(drop) ?? false }
        hosting.acceptsDrop = { [weak model] in
            guard let model else { return false }
            // A tile dragged out of our own shelf and back is not a new file.
            return model.preferences.shelfEnabled && !model.shelf.isDraggingOut
        }
        let panel = IslandPanel(contentRect: metrics?.notchRect ?? .zero)
        // A plain view is the content view, the hosting view only fills it: as a window's content
        // view, NSHostingView resizes a non-resizable window to its SwiftUI content every frame of
        // a transition (even with `sizingOptions = []`), which shrank the stage around the
        // animating island, pinned at its top-left corner, and crashed AppKit's constraints pass.
        let stage = IslandStageView(frame: CGRect(origin: .zero, size: panel.frame.size))
        stage.content.host(hosting)
        panel.contentView = stage
        for view in [stage] + stage.subviews { view.pressureConfiguration = .once }
        stageView = stage
        outlineMotion.attach(to: stage)
        model.island.outlineMover = outlineMotion
        // `NI_LAYER_MOTION=0` (measuring only): the page switch and the content's swap animated by
        // SwiftUI, as before `LeafLayerMotion`.
        if ProcessInfo.processInfo.environment["NI_LAYER_MOTION"] != "0" {
            model.island.startsPageMotion = { [model] from, to in
                // As `ExpandedView` lays the pages out: the incoming one waits on its side of the
                // shown one in the picker's order, and under Reduce Motion in its place.
                let isSwipe = PanelPageMotion.shared.isSwipeTurn
                PanelPageMotion.shared.isSwipeTurn = false
                if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                    return PanelPageMotion.shared.begin(duration: PageSlide.reducedDuration,
                                                        timing: CAMediaTimingFunction(name: .easeOut), glide: 0)
                }
                let order = model.pickerPages
                let side: CGFloat = (order.firstIndex(of: to) ?? 0) >= (order.firstIndex(of: from) ?? 0) ? 1 : -1
                if isSwipe {
                    // Two fingers turned it: a page's width, both pages seen (`PageSlide.Swipe`).
                    let curve = PageSlide.curve
                    return PanelPageMotion.shared.begin(
                        duration: PageSlide.duration,
                        timing: CAMediaTimingFunction(controlPoints: Float(curve.0), Float(curve.1), Float(curve.2), Float(curve.3)),
                        glide: side * PageSlide.distance * model.layout.factor,
                        carousel: .init(from: from, to: to, side: side, width: model.layout.size(for: .expanded(from)).width,
                                        spring: PageSlide.Swipe.spring))
                }
                let curve = PageSlide.curve
                return PanelPageMotion.shared.begin(duration: PageSlide.duration,
                                                    timing: CAMediaTimingFunction(controlPoints: Float(curve.0), Float(curve.1),
                                                                                  Float(curve.2), Float(curve.3)),
                                                    glide: side * PageSlide.distance * model.layout.factor)
            }
            // The content's swap, where it is a plain cross-fade (`IslandRootView`'s rule; Settings
            // has its own: `crossFadeToSettings`).
            model.island.startsContentSwap = { [model] from, to, duration in
                guard !from.isSettings, !to.isSettings,
                      model.activity.prefersReducedWork || model.power.isOnBattery || to.isAssistant else { return false }
                return ContentSwapMotion.shared.begin(duration: duration)
            }
            hosting.afterLayout = {
                PanelPageMotion.shared.follow()
                ContentSwapMotion.shared.follow()
                IslandRevealMotion.shared.follow()
            }
            IslandRevealMotion.shared.hostingLayer = hosting.layer
        }
        self.panel = panel
        hostingView = hosting
        return panel
    }

    // MARK: Staging

    private func willTransition(from: IslandPresentation, to: IslandPresentation) {
        if let kind = OpeningMeter.Kind.of(from: from, to: to, panelKept: model.island.isPanelKept) {
            OpeningMeter.shared.begin(kind)
        }
        // Covering macOS's AirPods card: raised while ours grows, is shown and shrinks.
        if Self.covers(to) || Self.covers(from) { panel?.level = IslandPanel.coveringLevel }
        updateRestLine(for: to, fades: true)
        reveal(from: from, to: to)
        guard let metrics else { return }
        let layout = model.layout
        let fromRect = StageGeometry.islandFrame(for: from, layout: stagedLayout ?? layout, metrics: metrics)
        let toRect = StageGeometry.islandFrame(for: to, layout: layout, metrics: metrics)
        grow(toCover: fromRect.union(toRect))
        if to.isSettings, !from.isSettings, !from.isIdle { crossFadeToSettings() }
    }

    /// The content grows out of the notch as the island opens (and as Siri grows out of the panel),
    /// and draws back into it as it closes (`IslandRevealMotion`). Not into or out of Settings
    /// (its own cross-fade), not under Reduce Motion.
    private func reveal(from: IslandPresentation, to: IslandPresentation) {
        guard ProcessInfo.processInfo.environment["NI_LAYER_MOTION"] != "0",
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              !from.isSettings, !to.isSettings else { return }
        let duration = model.preferences.animationDuration
        let growth = IslandPresentation.notchGrowth(from: from, to: to)
        if growth == true || (to.isAssistant && !from.isAssistant) {
            IslandRevealMotion.shared.open(duration: duration)
        } else if growth == false {
            IslandRevealMotion.shared.close(duration: duration)
        }
    }

    /// Into Settings the island's content cross-fades on the render server, as one picture: the
    /// panel's widgets (or Siri, or the pill) into Settings' ground. Faded by SwiftUI frame by
    /// frame, a busy main thread (Settings being set up, most of all the first time) held the fade
    /// still, and the widgets stood on the growing island for up to half a second (seen on video,
    /// v0.4.2 too). The island's own content swap is not animated then (`IslandContentStack`).
    private func crossFadeToSettings() {
        guard let layer = hostingView?.layer else { return }
        // What is on screen now (the grown stage, still the old content) is where the fade starts.
        CATransaction.flush()
        let fade = CATransition()
        fade.type = .fade
        fade.duration = Self.settingsCrossFade
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(fade, forKey: "settingsCrossFade")
    }

    /// As long as the content swap it replaces (`Motion.contentSwap`).
    static let settingsCrossFade: CFTimeInterval = 0.18

    private func grow(toCover islands: CGRect) {
        guard let metrics else { return }
        settle.cancel()
        let covered = inFlightIslands.map { $0.union(islands) } ?? islands
        inFlightIslands = covered
        stagedLayout = model.layout
        // Hit/hover region = the union too: the island is visibly large while it
        // closes, and a click on it then must not fall through.
        apply(frame: StageGeometry.transitionFrame(covering: covered, metrics: metrics), islands: covered)
    }

    /// Shrinks to the resting frame once the springs have settled, unless
    /// something newer happened meanwhile (which armed its own settle).
    private func armSettle() {
        let target = model.island.presentation
        let layout = model.layout
        settle.schedule(after: Motion.settleDuration(for: model.preferences.animationDuration)) { [weak self] in
            guard let self, self.model.island.presentation == target, self.model.layout == layout else { return }
            // Springs held mid-way (`demo/freeze`) have not settled: the stage stays large.
            guard LeanSpring.frozenTime == nil else { return }
            if !Self.covers(target) { self.panel?.level = IslandPanel.restingLevel }
            self.stageResting(for: target)
            // At rest again: what the graph's table grew by while the island was open is counted
            // once (`AliasTrim`), a few seconds on, off this thread.
            if !target.isOpen { AliasTrim.soon() }
        }
    }

    /// The AirPods card, when the user chose to cover macOS's own with it.
    private static func covers(_ presentation: IslandPresentation) -> Bool {
        if case .banner(.airPods) = presentation {
            return AirPodsSystemCard.current == .cover
        }
        if case .banner(.levelCovering) = presentation { return true }
        return false
    }

    private func stageResting(for presentation: IslandPresentation) {
        guard let metrics else { return }
        let layout = model.layout
        inFlightIslands = nil
        stagedLayout = layout
        apply(
            frame: StageGeometry.restingFrame(for: presentation, layout: layout, metrics: metrics),
            islands: StageGeometry.islandFrame(for: presentation, layout: layout, metrics: metrics)
        )
    }

    private func apply(frame: CGRect, islands: CGRect) {
        guard let panel, let hostingView else { return }
        guard !hostingView.isInUpdatePass else {
            Log.window.error("stage change requested inside the hosting view's update pass; deferred")
            restageNextTurn()
            return
        }
        let size = hostingView.frame.size
        stageView?.content.canvas = canvas(for: frame)
        hostingView.isWindowMoving = hostingView.frame.size == size && StageContentView.frame(of: stageView?.content.canvas ?? .zero, in: frame.size).size == size
        panel.stage(frame)
        hostingView.isWindowMoving = false
        hostingView.islandRect = StageGeometry.local(islands, in: frame)
        Log.window.debug("stage \(frame.logDescription, privacy: .public) island \(islands.logDescription, privacy: .public)")
    }

    /// The largest stage so far of this layout, on this screen; and what it was so for.
    private var standingCanvas: CGSize = .zero
    private var standingFor: (layout: IslandLayout, metrics: NotchMetrics)?

    /// What SwiftUI lays the island out on: the largest stage it had, from the open panel's on, so a
    /// window growing or shrinking round the island is not laid out again (`StageContentView`). Not
    /// for Settings and what is as large (`StageGeometry.standsOnCanvas`), and not on a screen of
    /// whole pixels, where a canvas centred on a window of another width could lie on half of one.
    private func canvas(for frame: CGRect) -> CGSize {
        guard let metrics, StageGeometry.standsOnCanvas(frame.size, layout: model.layout, metrics: metrics),
              NSScreen.screens.first(where: { $0.frame == metrics.screenFrame })?.backingScaleFactor ?? 1 >= 2 else { return .zero }
        let layout = model.layout
        if standingFor?.layout != layout || standingFor?.metrics != metrics {
            standingFor = (layout, metrics)
            standingCanvas = StageGeometry.restingFrame(for: .expanded(.home), layout: layout, metrics: metrics).size
        }
        standingCanvas = StageGeometry.canvas(standingCanvas, covering: frame.size)
        return standingCanvas
    }

    /// Re-derives the stage from the state of the next turn (the frame asked for now may be stale
    /// by then): the in-flight union while a transition runs, else the resting frame.
    private func restageNextTurn() {
        guard !isRestagePending else { return }
        isRestagePending = true
        Task { [weak self] in
            guard let self else { return }
            self.isRestagePending = false
            guard self.isStarted, let metrics = self.metrics else { return }
            if let covered = self.inFlightIslands {
                self.apply(frame: StageGeometry.transitionFrame(covering: covered, metrics: metrics), islands: covered)
            } else {
                self.stageResting(for: self.model.island.presentation)
            }
        }
    }

    /// `demo/state`. The probe is where SwiftUI placed a box laid out exactly like the island, so a
    /// stale hosting size or offset shows up as `offset` ≠ 0 against the notch centre.
    func logState() {
        guard let panel, let hostingView, let metrics else {
            Log.window.notice("state: no panel or no screen")
            return
        }
        let presentation = model.island.presentation
        let expected = StageGeometry.islandFrame(for: presentation, layout: model.layout, metrics: metrics)
        let measured = probe.island.isNull ? CGRect.null : CGRect(
            x: panel.frame.minX + probe.island.minX,
            y: panel.frame.maxY - probe.island.maxY,
            width: probe.island.width,
            height: probe.island.height
        )
        let offset = measured.isNull ? .nan : measured.midX - metrics.notchRect.midX
        Log.window.notice("""
            state: \(String(describing: presentation), privacy: .public) \
            panel \(panel.frame.logDescription, privacy: .public) visible \(panel.isVisible, privacy: .public) \
            islandRect \(hostingView.islandRect.logDescription, privacy: .public) \
            hosting \(hostingView.frame.logDescription, privacy: .public) \
            swiftUI root \(self.probe.root.logDescription, privacy: .public) \
            island \(measured.logDescription, privacy: .public) expected \(expected.logDescription, privacy: .public) \
            offset \(offset, privacy: .public)
            """)
        if let root = panel.contentView?.layer {
            // The layer tree the render server draws, for energy work (what a frame re-renders).
            let path = NSTemporaryDirectory() + "ni-layers.txt"
            try? LayerDump.describe(root).write(toFile: path, atomically: true, encoding: .utf8)
            Log.window.notice("state: layer tree in \(path, privacy: .public)")
        }
        if let root = SettingsWindow.current?.contentView?.layer {
            let path = NSTemporaryDirectory() + "ni-settings-layers.txt"
            try? LayerDump.describe(root).write(toFile: path, atomically: true, encoding: .utf8)
            Log.window.notice("state: Settings' layer tree in \(path, privacy: .public)")
        }
    }

    // MARK: Layout changes

    /// A scale change keeps the presentation, so no transition stages the
    /// window for it; without this an island enlarged while open is clipped
    /// (legacy bug). Metric changes arrive here too, already handled by reanchor.
    private func observeLayout() {
        let generation = observationGeneration
        withObservationTracking {
            _ = model.layout
        } onChange: { [weak self] in
            // onChange runs before the new value is stored: read it next turn.
            Task { @MainActor in self?.layoutChanged(generation) }
        }
    }

    private func layoutChanged(_ generation: Int) {
        guard isStarted, generation == observationGeneration else { return }
        observeLayout()
        let layout = model.layout
        guard let metrics, let old = stagedLayout, old != layout else { return }
        let presentation = model.island.presentation
        let oldRect = StageGeometry.islandFrame(for: presentation, layout: old, metrics: metrics)
        let newRect = StageGeometry.islandFrame(for: presentation, layout: layout, metrics: metrics)
        guard oldRect != newRect else {
            stagedLayout = layout
            // A settle under way was for the old layout and lets go now (`armSettle`): the stage stayed
            // large, taking the menu bar's clicks around the island, until the next transition.
            if inFlightIslands != nil { armSettle() }
            return
        }
        grow(toCover: oldRect.union(newRect))
        armSettle()
    }
}

/// Where SwiftUI last placed the root and an island-shaped probe, in hosting-view coordinates
/// (top-left origin). Plain storage, not observed: writing it must never re-render anything.
final class StageProbe {
    var root: CGRect = .null
    var island: CGRect = .null
}

/// Concrete root type for the hosting view, so the root is not type-erased
/// behind `AnyView`.
private struct IslandWindowRoot: View {
    let model: AppModel
    let probe: StageProbe

    var body: some View {
        IslandRootView()
            .environment(model)
            .background(alignment: .top) {
                // Laid out like the island (top-centred, size from the layout), never animated:
                // it reports where the island is headed, which is what `demo/state` compares.
                let size = model.layout.size(for: model.island.presentation)
                Color.clear
                    .frame(width: size.width, height: size.height)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { probe.island = $0 }
                    .transaction { $0.animation = nil }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { probe.root = $0 }
    }
}

extension CGRect {
    /// Compact, locale-free form for the log: `x,y w×h`.
    nonisolated var logDescription: String {
        isNull ? "null" : "\(minX),\(minY) \(width)×\(height)"
    }
}

/// `demo/state`'s dump of the island window's layers: class, frame, and whatever makes the render
/// server work per frame (masks, filters, shadows, backdrops, running animations).
enum LayerDump {
    /// `NI_LAYER_DETAIL=1`: every layer's exact frame, corners, colour and gradient too.
    static let detailed = ProcessInfo.processInfo.environment["NI_LAYER_DETAIL"] == "1"

    static func describe(_ layer: CALayer, depth: Int = 0) -> String {
        var line = String(repeating: "  ", count: depth) + String(describing: type(of: layer))
        line += " \(layer.frame.integral)"
        if let name = layer.name, name.hasPrefix("ni.") { line += " “\(name)”" }
        if layer.isHidden { line += " hidden" }
        if layer.opacity < 1 { line += " opacity=\(layer.opacity)" }
        if layer.mask != nil { line += " MASK" }
        if layer.masksToBounds { line += " clips" }
        if let filters = layer.filters, !filters.isEmpty { line += " filters=\(filters)" }
        if let filters = layer.backgroundFilters, !filters.isEmpty { line += " bgfilters=\(filters)" }
        if let filter = layer.compositingFilter { line += " comp=\(filter)" }
        if layer.shadowOpacity > 0 { line += " SHADOW(\(layer.shadowOpacity), r \(layer.shadowRadius), path \(layer.shadowPath != nil))" }
        if layer.contents != nil { line += " contents" }
        if detailed {
            line += " frame=\(layer.frame) r=\(layer.cornerRadius) \(layer.cornerCurve.rawValue) scale=\(layer.contentsScale) edge=\(layer.edgeAntialiasingMask.rawValue) aa=\(layer.allowsEdgeAntialiasing) flipped=\(layer.isGeometryFlipped)"
            if let color = layer.backgroundColor { line += " bg=\(color.components ?? []) \(color.colorSpace?.name as String? ?? "?")" }
            if let gradient = layer as? CAGradientLayer {
                line += " gradient \(gradient.startPoint)→\(gradient.endPoint) \(gradient.locations ?? []) \(gradient.type.rawValue) \((gradient.colors ?? []).map { ($0 as! CGColor).components ?? [] })"
            }
        }
        if let keys = layer.animationKeys(), !keys.isEmpty { line += " anim=\(keys)" }
        if let mask = layer.mask { line += "\n" + String(repeating: "  ", count: depth + 1) + "mask: " + describe(mask, depth: depth + 2).trimmingCharacters(in: .whitespaces) }
        var out = line
        for sub in layer.sublayers ?? [] { out += "\n" + describe(sub, depth: depth + 1) }
        return out
    }
}
