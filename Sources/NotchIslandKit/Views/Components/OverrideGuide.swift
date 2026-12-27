import AppKit
import SwiftUI

/// What macOS calls the buttons on the way to Accessibility since 27.3, in the language System Settings speaks.
///
/// 27.3 moved what an app needs to see and move other apps' windows and to catch keys from Accessibility (now only for apps with Apple's
/// entitlement for assistive technology) to a list of its own, "System & App Protection Override". No question comes up for it any more, and
/// an app that asks is not put into it: the user adds it by hand.
nonisolated enum OverrideLabels {
    static let list = label("ACCESSIBILITY", "System & App Protection Override")
    static let recentlyRequested = label("ACCESSIBILITY_ADD_MENU_RECENTLY_REQUESTED", "Recently Requested")
    static let chooseApp = label("ACCESSIBILITY_ADD_MENU_CHOOSE_APP", "Choose App…")
    static let override = label("ACCESSIBILITY_ADD_BYPASS", "Override System Protections")
    static let ok = label("BYPASS_APPROVAL_OK", "OK")
    static let allow = label("ACCESSIBILITY_BYPASS_ALLOW", "Allow System & App Protection Override")

    /// System Settings' own words; the English ones where macOS has moved them.
    static func label(_ key: String, _ english: String) -> String {
        guard let bundle = Bundle(path: "/System/Library/ExtensionKit/Extensions/SecurityPrivacyExtension.appex") else { return english }
        let languages = Bundle.preferredLocalizations(from: bundle.localizations, forPreferences: Locale.preferredLanguages)
        let text = bundle.localizedString(forKey: key, value: english, table: nil, localizations: languages.map { Locale.Language(identifier: $0) })
        return text.isEmpty || text == key ? english : text
    }

    /// The steps, for the guide and for About ▸ Permissions.
    static func steps(app: String) -> [String] {
        [String(localized: "Click **+** under the list."),
         String(localized: "Choose **\(app)**. Not there? **\(chooseApp)**, then \(app) in Applications."),
         String(localized: "Click **\(override)**."),
         String(localized: "Click every **\(ok)**, then **\(allow)**.")]
    }
}

/// The steps beside System Settings while its list is open: macOS neither asks nor offers a switch there (`OverrideLabels`). It goes as soon
/// as the app is allowed, with System Settings, or at Not Now; it never lies over System Settings' own window.
final class OverrideGuide: NSPanel {
    private static var current: OverrideGuide?
    private var watch: Task<Void, Never>?
    private let state = OverrideGuideState()

    nonisolated static let width: CGFloat = 320
    /// Around the card, for its shadow.
    nonisolated static let margin: CGFloat = 24
    nonisolated static let gap: CGFloat = 12
    nonisolated static let look: Duration = .milliseconds(500)
    /// Looks without System Settings in sight: it takes a moment to open, and one to be sure that it is gone.
    nonisolated static let looksGone = 10
    nonisolated static let looksAtMost = 1200

    static var isShown: Bool { current != nil }

    static func show() {
        guard current == nil else { return }
        let guide = OverrideGuide()
        current = guide
        guide.start()
    }

    static func hide() {
        guard let guide = current else { return }
        current = nil
        guide.watch?.cancel()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            guide.animator().alphaValue = 0
        } completionHandler: {
            MainActor.assumeIsolated {
                guide.orderOut(nil)
                guide.contentView = nil
            }
        }
    }

    private init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .floating
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        let host = NSHostingView(rootView: OverrideGuideView(state: state) { OverrideGuide.hide() }.padding(Self.margin))
        contentView = host
        setContentSize(host.fittingSize)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    /// Liquid Glass is live only in a window with the active appearance, and the app is never the active one.
    @objc(_hasActiveAppearanceIgnoringKeyFocus) private func guideHasActiveAppearanceIgnoringKeyFocus() -> Bool { true }
    /// The same for its button, which looked switched off.
    @objc(_hasActiveControls) private func guideHasActiveControls() -> Bool { true }

    private func start() {
        watch = Task { [weak self] in
            var away = 0
            for _ in 0..<Self.looksAtMost {
                guard !Task.isCancelled, let self else { return }
                if AXIsProcessTrusted() {
                    self.state.isAllowed = true
                    try? await Task.sleep(for: .seconds(2))
                    break
                }
                if let settings = Self.systemSettingsFrame() {
                    away = 0
                    self.place(beside: settings)
                } else {
                    away += 1
                    if away >= Self.looksGone { break }
                }
                try? await Task.sleep(for: Self.look)
            }
            guard !Task.isCancelled else { return }
            Self.hide()
        }
    }

    private func place(beside settings: CGRect) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.intersects(settings) }) ?? NSScreen.main else { return }
        let card = CGSize(width: frame.width - 2 * Self.margin, height: frame.height - 2 * Self.margin)
        let origin = Self.origin(of: card, beside: settings, on: screen.visibleFrame)
        let target = CGPoint(x: origin.x - Self.margin, y: origin.y - Self.margin)
        guard isVisible else {
            setFrameOrigin(target)
            alphaValue = 0
            orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.25
                animator().alphaValue = 1
            }
            return
        }
        guard abs(frame.minX - target.x) > 1 || abs(frame.minY - target.y) > 1 else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            animator().setFrameOrigin(target)
        }
    }

    /// Right of the window, else left of it, tops level; with no room on either side, in the screen's lower right corner.
    nonisolated static func origin(of card: CGSize, beside window: CGRect, on screen: CGRect) -> CGPoint {
        let y = min(max(window.maxY - card.height, screen.minY + gap), screen.maxY - card.height - gap)
        if window.maxX + gap + card.width <= screen.maxX { return CGPoint(x: window.maxX + gap, y: y) }
        if window.minX - gap - card.width >= screen.minX { return CGPoint(x: window.minX - gap - card.width, y: y) }
        return CGPoint(x: screen.maxX - card.width - gap, y: screen.minY + gap)
    }

    /// The window of System Settings that is in sight, in AppKit's coordinates.
    private static func systemSettingsFrame() -> CGRect? {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: PermissionsSection.systemSettingsID).first,
              let top = NSScreen.screens.first?.frame.maxY else { return nil }
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []
        let frames = list.compactMap { window -> CGRect? in
            guard window[kCGWindowOwnerPID] as? pid_t == app.processIdentifier, window[kCGWindowLayer] as? Int == 0,
                  let bounds = window[kCGWindowBounds] as? NSDictionary else { return nil }
            return CGRect(dictionaryRepresentation: bounds)
        }
        // The window itself, not a sheet on it.
        guard let largest = frames.max(by: { $0.width * $0.height < $1.width * $1.height }), largest.width > 300 else { return nil }
        return CGRect(x: largest.minX, y: top - largest.maxY, width: largest.width, height: largest.height)
    }
}

@Observable final class OverrideGuideState {
    var isAllowed = false
}

private struct OverrideGuideView: View {
    let state: OverrideGuideState
    let close: () -> Void

    /// `.secondary` fades away on glass in a window that is not the active one.
    private static let quiet = Color.primary.opacity(0.7)
    private static let app = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Mac-Notch"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(state.isAllowed ? "\(Self.app) is allowed" : "Add \(Self.app) to this list")
                        .font(.headline)
                    Text(state.isAllowed ? "Everything works now." : "macOS wants you to do it yourself.")
                        .font(.caption)
                        .foregroundStyle(Self.quiet)
                }
                Spacer(minLength: 0)
                if state.isAllowed {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.green)
                }
            }
            VStack(alignment: .leading, spacing: 9) {
                ForEach(Array(OverrideLabels.steps(app: Self.app).enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 9) {
                        Image(systemName: "\(index + 1).circle.fill")
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, state.isAllowed ? Color.gray : Color.blue)
                        Text(LocalizedStringKey(step))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .font(.callout)
            Text("macOS warns that the app could then see and control everything. \(Self.app) uses it for the volume and brightness keys, its Spotlight shortcut and other apps' windows. The rest works without it.")
                .font(.caption)
                .foregroundStyle(Self.quiet)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(action: close) { Text(state.isAllowed ? "Done" : "Not Now").foregroundStyle(Color.primary) }
                    .buttonStyle(.glass)
            }
        }
        .padding(18)
        .frame(width: OverrideGuide.width)
        .glassEffect(.regular, in: .rect(cornerRadius: 26, style: .continuous))
        .animation(.smooth(duration: 0.25), value: state.isAllowed)
    }
}
