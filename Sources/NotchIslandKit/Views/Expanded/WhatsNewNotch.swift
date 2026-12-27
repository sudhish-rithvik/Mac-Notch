import SwiftUI

/// 0.9.7's tiles: the agents beside the notch and in it, the island that stands still, Settings' new pages. The app's own views with
/// made-up content — nothing of what is on this Mac, but for the agents' own icons where they are installed. With Reduce Motion, or
/// while the page is hidden, nothing in them moves.
struct NotchPictureView: View {
    let picture: ReleaseNotes.Highlight.NotchPicture

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.panelHiding) private var panelHiding

    var body: some View {
        let animate = !reduceMotion && panelHiding?.isHidden != true
        Group {
            switch picture {
            case .agents: AgentsTile(animate: animate)
            case .rows: AgentRowsTile()
            case .choose: ChooseAgentsTile(animate: animate)
            case .spaces: SpacesTile(animate: animate)
            case .settings: SettingsPagesTile(animate: animate)
            case .battery: BatteryChartTile()
            case .oneTap: OneTapTile(animate: animate)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.controlActiveState, .key)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Now Playing's pill with four agents outside it, at work, then asking, then done, and what their dots say.
private struct AgentsTile: View {
    let animate: Bool

    private static let order: [AgentBrand] = [.claude, .codex, .antigravity, .t3]
    /// One changes at a time, as it goes in a day; the last is the first again.
    private static let moments: [[AgentSession.State]] = [
        [.working, .working, .asks, .working],
        [.done, .working, .asks, .working],
        [.done, .working, .working, .working],
        [.done, .asks, .working, .working],
        [.done, .asks, .working, .done],
        [.working, .working, .working, .done],
    ]
    @State private var index = 0

    private static let photo = CGSize(width: 288, height: 76)
    /// How large it is against an activity's photograph.
    private static let zoom: CGFloat = 1.24

    var body: some View {
        let marks = zip(Self.order, Self.moments[index]).map { AgentMark(brand: $0, state: $1) }
        VStack(spacing: 13) {
            NowPlayingPicture(agents: marks, size: CGSize(width: Self.photo.width * 1.1, height: Self.photo.height / Self.zoom))
                .environment(\.settingsPictureScale, Self.zoom)
                .environment(\.settingsPictureRadius, 0)
                .frame(width: Self.photo.width, height: Self.photo.height)
                .clipShape(.rect(cornerRadius: 13, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(.white.opacity(0.16)) }
                .shadow(color: .green.opacity(0.4), radius: 13)
            HStack(spacing: 13) {
                ForEach([AgentSession.State.working, .asks, .done], id: \.self) { state in
                    HStack(spacing: 5) {
                        AgentDot(state: state, side: 8)
                        Text(verbatim: AgentStyle.name(state).localizedCapitalizedFirst)
                    }
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white.opacity(0.85))
        }
        .scaled(CGSize(width: 294, height: 112))
        .looping(animate, holds: [2.4, 1.9, 1.9, 1.9, 2.4, 1.6]) { index = 0 } step: { index = $0 }
    }
}

/// The rows of the open island, on its dark ground.
private struct AgentRowsTile: View {
    private static let items: [LiveItem] = {
        var shows = AgentSettings()
        shows.showsMachine = false
        return AgentDemo.several.sessions(now: .now).map { LiveItem($0, shows, canOpen: true) }
    }()

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Self.items) { LiveRow(item: $0, height: 44) }
        }
        // The time stands still: a picture is not drawn again every second.
        .environment(\.isWidgetPreview, true)
        .foregroundStyle(.white)
        .padding(.vertical, 5)
        .padding(.leading, 6)
        .padding(.trailing, 10)
        .frame(width: 288)
        .background(.black.opacity(0.42), in: .rect(cornerRadius: 20, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.16)) }
        .shadow(color: .yellow.opacity(0.32), radius: 13)
        .scaled(CGSize(width: 292, height: 146))
    }
}

/// The agents' tiles of Settings, one of them switched off and on again.
private struct ChooseAgentsTile: View {
    let animate: Bool
    @State private var isOff = false

    var body: some View {
        HStack(spacing: 7) {
            ForEach([AgentBrand.claude, .codex, .antigravity, .vibe, .t3], id: \.self) { brand in
                let isOn = !(isOff && brand == .antigravity)
                AgentIcon(brand: brand, side: 26)
                    .saturation(isOn ? 1 : 0)
                    .opacity(isOn ? 1 : 0.4)
                    .frame(width: 41, height: 41)
                    .background(.white.opacity(0.08), in: .rect(cornerRadius: 11, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(isOn ? Color.islandAccent : .white.opacity(0.14), lineWidth: isOn ? 2.5 : 1)
                    }
            }
        }
        .shadow(color: .teal.opacity(0.5), radius: 10)
        .scaled(CGSize(width: 240, height: 48))
        .looping(animate, holds: [2.6, 1.7]) { isOff = false } step: { next in withAnimation(.easeOut(duration: 0.2)) { isOff = next == 1 } }
    }
}

/// Two desktops going by under the island, which stands where it is.
private struct SpacesTile: View {
    let animate: Bool
    @State private var second = false

    private static let size = CGSize(width: 188, height: 150)
    private static let screen = CGSize(width: 188, height: 112)
    /// How large it is against an activity's photograph.
    private static let zoom: CGFloat = 1.16

    var body: some View {
        VStack(spacing: 10) {
            ZStack(alignment: .top) {
                HStack(spacing: 7) {
                    desktop(.system) { window(.indigo, x: 0.42, y: 0.56, width: 0.62) }
                    desktop(.systemLight) {
                        window(.white, x: 0.35, y: 0.6, width: 0.46)
                        window(.white, x: 0.74, y: 0.66, width: 0.36)
                    }
                }
                .frame(width: Self.screen.width, alignment: .leading)
                .offset(x: second ? -(Self.screen.width + 7) : 0)
                NowPlayingPicture(size: CGSize(width: IslandPhoto.activitySize.width, height: Self.screen.height / Self.zoom), isOnDesktop: false)
                    .environment(\.settingsPictureScale, Self.zoom)
                    .frame(width: Self.screen.width)
            }
            .frame(width: Self.screen.width, height: Self.screen.height)
            .clipShape(.rect(cornerRadius: 13, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(.white.opacity(0.16)) }
            .shadow(color: .cyan.opacity(0.45), radius: 13)
            Image(systemName: "hand.draw.fill")
                .font(.system(size: 22))
                .foregroundStyle(.white)
                .offset(x: second ? -30 : 30)
                .shadow(color: .cyan.opacity(0.5), radius: 7)
        }
        .scaled(Self.size)
        .looping(animate, holds: [2.2, 2.2]) { second = false } step: { next in withAnimation(.smooth(duration: 0.75)) { second = next == 1 } }
    }

    private func desktop(_ style: DesktopBackdropStyle, @ViewBuilder _ windows: () -> some View) -> some View {
        ZStack {
            DesktopBackdrop(style: style, detail: .miniature)
            windows()
        }
        .frame(width: Self.screen.width, height: Self.screen.height)
        .clipped()
    }

    /// An app's window, empty: only to be seen going by.
    private func window(_ color: Color, x: CGFloat, y: CGFloat, width: CGFloat) -> some View {
        let w = Self.screen.width * width
        return RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(color.opacity(0.62))
            .overlay(alignment: .topLeading) {
                HStack(spacing: 3) {
                    ForEach([Color.red, .yellow, .green], id: \.self) { Circle().fill($0).frame(width: 4.5, height: 4.5) }
                }
                .padding(6)
            }
            .overlay { RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.white.opacity(0.3), lineWidth: 0.5) }
            .frame(width: w, height: w * 0.56)
            .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
            .position(x: Self.screen.width * x, y: Self.screen.height * y)
    }
}

/// Settings' own list of pages, going through the three that were one.
private struct SettingsPagesTile: View {
    let animate: Bool
    private static let pages: [IslandSettingsPane] = [.general, .widgets, .music, .activities, .agents]
    private static let new: [IslandSettingsPane] = [.music, .activities, .agents]
    @State private var index = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Self.pages) { pane in
                let isPicked = Self.new[index] == pane
                HStack(spacing: 8) {
                    PaneTile(pane: pane, side: 21)
                    Text(verbatim: pane.title)
                        .font(.system(size: 13, weight: .medium))
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.white.opacity(Self.new.contains(pane) ? 1 : 0.55))
                .padding(.horizontal, 7)
                .frame(height: 29)
                .background(.white.opacity(isPicked ? 0.17 : 0), in: .rect(cornerRadius: 9, style: .continuous))
            }
        }
        .padding(6)
        .frame(width: 184)
        .background(.black.opacity(0.42), in: .rect(cornerRadius: 17, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(.white.opacity(0.16)) }
        .shadow(color: .orange.opacity(0.42), radius: 13)
        .scaled(CGSize(width: 188, height: 165))
        .looping(animate, holds: [1.8, 1.8, 1.8]) { index = 0 } step: { next in withAnimation(.easeInOut(duration: 0.25)) { index = next } }
    }
}

/// A day on the Battery Chart: a night asleep, and a while on the charger.
private struct BatteryChartTile: View {
    /// 20:41 on the day the version came.
    private static let evening = DemoWidget.date.addingTimeInterval(11 * 3600)

    var body: some View {
        DemoWidget(.batteryChart, 5, 3, at: Self.evening)
            .shadow(color: .green.opacity(0.45), radius: 13)
            .scaled(DemoWidget.size(5, 3))
    }
}

/// A finger on the trackpad, and one tap felt for one click.
private struct OneTapTile: View {
    let animate: Bool
    @State private var isPressed = false
    @State private var ring = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(.white.opacity(isPressed ? 0.16 : 0.1))
                .overlay { RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(.white.opacity(0.24)) }
                .frame(width: 104, height: 62)
                .scaleEffect(isPressed ? 0.965 : 1)
            Circle().strokeBorder(.blue, lineWidth: 2.5)
                .frame(width: 30, height: 30)
                .scaleEffect(ring ? 1.9 : 0.6)
                .opacity(ring ? 0 : isPressed ? 1 : 0)
                .offset(y: -8)
            Image(systemName: "hand.point.up.left.fill")
                .font(.system(size: 27))
                .foregroundStyle(.white)
                .scaleEffect(isPressed ? 0.9 : 1, anchor: .topLeading)
                .offset(x: 9, y: 7)
        }
        .shadow(color: .blue.opacity(0.5), radius: 11)
        .scaled(CGSize(width: 150, height: 68))
        .looping(animate, holds: [1.5, 0.22, 0.6]) { isPressed = false; ring = false } step: { step in
            switch step {
            case 1: withAnimation(.easeOut(duration: 0.09)) { isPressed = true }
            case 2: withAnimation(.easeOut(duration: 0.55)) { ring = true; isPressed = false }
            default: ring = false
            }
        }
    }
}
