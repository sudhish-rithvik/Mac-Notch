import SwiftUI

/// A horizontal ruler of minutes under a fixed centre marker, like the iPhone's Dynamic Island timer: scroll it (trackpad or
/// wheel) or drag it (mouse) to set it.
///
/// It is a real scroll view (`RulerScrollView`), so the trackpad gets native momentum and the ruler settles on a whole
/// minute. Minutes up to the selection are drawn in full orange, the rest dimmed, and the ruler fades out towards both ends.
struct TimerRuler: View {
    /// The selected minute; 0 is a landmark, the ruler never settles on it.
    @Binding var minutes: Int
    /// While a timer runs the ruler shows the remaining minutes and cannot be moved.
    var isEditable = true
    /// Called when the user starts or ends moving it (keeps the island open meanwhile).
    var onInteraction: (Bool) -> Void = { _ in }
    /// The pointer is over what the ruler is in (its widget): the scroll view is ready before the fingers reach the ruler. A
    /// two-finger scroll begun on the resting picture was not the scroll view's (it takes a gesture from its start): the
    /// first swipe did nothing.
    var isAwake = false

    nonisolated static let range = 0...TimerDraft.range.upperBound
    nonisolated static let tickSpacing: CGFloat = 8
    static let tint = Color.orange
    private static let markerSize: CGFloat = 6

    var body: some View {
        VStack(spacing: 1) {
            RestingRulerTrack(minutes: $minutes, isEditable: isEditable, isAwake: isAwake, onInteraction: onInteraction)
                .clipped()
            marker
        }
        .modifier(RulerAccessibility(minutes: $minutes, isEditable: isEditable))
    }

    /// The triangle exactly at the centre, over the selected tick, and the unit's name past it, standing on its base.
    private var marker: some View {
        let slot = TextSlot(size: 9, least: 6, weight: .medium, design: .rounded, tone: .accent), band = LayoutKit.band(slot.size)
        let room = CGRect(x: Self.markerSize * 0.55 + 3, y: Self.markerSize * 0.42 - band, width: 60, height: band)
        return Image(systemName: "arrowtriangle.up.fill")
            .font(.system(size: Self.markerSize))
            .foregroundStyle(Self.tint)
            .frame(maxWidth: .infinity)
            .overlay { InnerText(part: .innerText(.rulerUnit, room, slot), text: String(localized: "min"), tint: Self.tint) }
            .accessibilityHidden(true)
    }
}

/// The ruler to assistive apps: one element, its value read here and not in the ruler's body (it
/// changes at every tick of a swipe, and the body then built the scale and the marker again).
private struct RulerAccessibility: ViewModifier {
    @Binding var minutes: Int
    let isEditable: Bool

    func body(content: Content) -> some View {
        content
            .accessibilityElement()
            .accessibilityLabel("Timer length")
            .accessibilityValue("\(minutes) minutes")
            .accessibilityAdjustableAction { direction in
                guard isEditable else { return }
                switch direction {
                case .increment: minutes = clamp(minutes + 1)
                case .decrement: minutes = clamp(minutes - 1)
                @unknown default: break
                }
            }
    }

    private func clamp(_ value: Int) -> Int {
        min(max(value, TimerDraft.range.lowerBound), TimerDraft.range.upperBound)
    }
}

/// A tick of the scale: a capsule, a minute that is not a fifth shorter at both ends. Drawn by `RulerPicture` at rest and by
/// `RulerScaleView` while the ruler is live, both from these.
nonisolated enum Tick {
    static let width: CGFloat = 2.5
    /// Above and below a minute that is not a fifth.
    static let minorInset: CGFloat = 3

    /// Full up to the value, dimmed past it, and only just seen outside its scale: with a short time set, half of the ruler
    /// was empty.
    static func opacity(_ minute: Int, value: Int) -> Double {
        TimerRuler.range.contains(minute) ? minute > value ? 0.35 : 1 : 0.15
    }

    static func inset(_ minute: Int) -> CGFloat { minute % 5 == 0 ? 0 : minorInset }
}

/// The scale as a picture until the pointer comes over it (or it moves), then the scroll view
/// (`RulerScale`). At rest the two draw the same pixels; a running countdown, which moves on
/// every minute, keeps the scroll view. (The picture is from when the scroll view was SwiftUI's:
/// that one was over half of the timer widget's cost on every opening of the island.)
private struct RestingRulerTrack: View {
    @Binding var minutes: Int
    let isEditable: Bool
    let isAwake: Bool
    let onInteraction: (Bool) -> Void

    @State private var isHovered = false
    @State private var isInteracting = false

    var body: some View {
        ZStack {
            if !isEditable || isHovered || isInteracting || isAwake {
                LiveRulerTrack(minutes: $minutes, isEditable: isEditable) { interacting in
                    isInteracting = interacting
                    onInteraction(interacting)
                }
            } else {
                RulerPicture(value: min(max(minutes, TimerDraft.range.lowerBound), TimerDraft.range.upperBound))
            }
        }
        .onHover { isHovered = $0 }
    }
}

/// The live scale (`RulerScale`) on its value. A view of its own: it alone reads the value while
/// the ruler moves (the views around it are not built again at every tick).
private struct LiveRulerTrack: View {
    @Binding var minutes: Int
    let isEditable: Bool
    let onInteraction: (Bool) -> Void

    var body: some View {
        RulerScale(value: minutes, first: isEditable ? TimerDraft.range.lowerBound : 0, isEditable: isEditable) { value in
            if value != minutes { minutes = value }
        } onInteraction: { interacting in
            onInteraction(interacting)
        }
        .mask { RulerFade() }
    }
}

/// The resting scale: the same ticks where the scroll view puts them with the value centred, with
/// the same fade at both ends — no scroll view to build and align: each tick is its bare capsule. About a third of the timer
/// widget's cost on every opening of the panel (measured).
struct RulerPicture: View {
    let value: Int

    var body: some View {
        GeometryReader { proxy in
            let spacing = TimerRuler.tickSpacing, centre = proxy.size.width / 2, reach = Int(ceil(centre / spacing)) + 1
            ZStack(alignment: .topLeading) {
                ForEach(value - reach...value + reach, id: \.self) { minute in
                    let inset = Tick.inset(minute)
                    // Left unrounded: SwiftUI puts the capsule on whole pixels (`RulerScaleView` does the same for its layers).
                    RoundedRectangle(cornerRadius: Tick.width / 2, style: .continuous)
                        .fill(TimerRuler.tint.opacity(Tick.opacity(minute, value: value)))
                        .frame(width: Tick.width, height: max(0, proxy.size.height - 2 * inset))
                        .offset(x: centre + CGFloat(minute - value) * spacing - Tick.width / 2, y: inset)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .mask { RulerFade() }
        .contentShape(.rect)
    }
}

/// The scale fades out towards both ends.
private struct RulerFade: View {
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: 0.18),
                .init(color: .black, location: 0.82),
                .init(color: .clear, location: 1),
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }
}
