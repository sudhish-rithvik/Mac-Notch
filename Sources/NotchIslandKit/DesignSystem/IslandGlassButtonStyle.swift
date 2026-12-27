import SwiftUI

/// The island's buttons are the system's own Liquid Glass buttons (`.glass`, `.glassProminent`):
/// native metrics, press feedback, hover and accessibility, sized by the control size like any
/// other macOS button. A circle shows its symbol only (the title stays the accessibility label).
nonisolated enum IslandButtonShape: Sendable {
    case capsule, circle
}

extension View {
    @ViewBuilder func islandButton(_ shape: IslandButtonShape = .capsule, prominent: Bool = false) -> some View {
        let shaped = buttonBorderShape(shape == .circle ? .circle : .capsule).labelStyle(IslandButtonLabelStyle(iconOnly: shape == .circle))
        if prominent { shaped.buttonStyle(.glassProminent) } else { shaped.buttonStyle(.glass(Glass.regular.interactive())) }
    }
}

/// A circle shows the symbol alone; a capsule its symbol and title.
private struct IslandButtonLabelStyle: LabelStyle {
    let iconOnly: Bool

    func makeBody(configuration: Configuration) -> some View {
        if iconOnly {
            configuration.icon
        } else {
            HStack(spacing: Metrics.Spacing.xSmall) {
                configuration.icon
                configuration.title
            }
        }
    }
}

extension View {
    /// A row of mutually exclusive choices: the system's tab bar — a segmented control in the tabs role — with the
    /// capsule corners of the system's buttons.
    ///
    /// Measured again once shown (`SegmentedControlRemeasure`): SwiftUI sized the system's bar to
    /// its segments' own widths while the bar spreads them equally, and it widened on the first click.
    /// (macOS 26 has no tabs role: its plain segmented control.)
    @ViewBuilder func choiceBar() -> some View {
        if #available(macOS 27.0, *) {
            pickerStyle(.tabs)
                .buttonBorderShape(.capsule)
                .background(SegmentedControlRemeasure())
        } else {
            pickerStyle(.segmented)
                .buttonBorderShape(.capsule)
                .background(SegmentedControlRemeasure())
        }
    }
}

/// Tells the system's segmented bar next to it to measure itself again once it is in a window: a turn after it appears —
/// outside any layout pass (resizing it inside one stopped the app) — and only when it is short.
private struct SegmentedControlRemeasure: NSViewRepresentable {
    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) {}

    final class Probe: NSView {
        /// Tries left for a bar not laid out yet (one coming in with an animation has no size at
        /// first, and is not found under the probe).
        private var retries = 5

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            DispatchQueue.main.async { [weak self] in self?.remeasure() }
        }

        private func remeasure() {
            guard window != nil else { return }
            let area = convert(bounds, to: nil)
            func find(_ view: NSView) -> NSSegmentedControl? {
                if let control = view as? NSSegmentedControl, control.convert(control.bounds, to: nil).intersects(area) { return control }
                return view.subviews.lazy.compactMap(find).first
            }
            // From the nearest common ancestor outwards, not the whole window.
            var ancestor = superview
            for _ in 0..<6 {
                guard let current = ancestor else { break }
                if let control = find(current) {
                    if control.frame.width + 0.5 < control.intrinsicContentSize.width { control.invalidateIntrinsicContentSize() }
                    return
                }
                ancestor = current.superview
            }
            guard retries > 0 else { return }
            retries -= 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in self?.remeasure() }
        }
    }
}
