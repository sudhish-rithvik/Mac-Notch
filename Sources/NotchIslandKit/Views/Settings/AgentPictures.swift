import SwiftUI

/// The agents beside the notch as the switches under it have them (AI Live Activities ▸ Beside the Notch): the pill at its real
/// sizes and its real icons and dots, made-up agents outside the music. Not a photograph: one could not follow the switches.
struct AgentsBesidePicture: View {
    let settings: AgentSettings

    var body: some View {
        let demo = AgentDemo.many.sessions(now: .now)
        let states = settings.showsWorking && settings.besideMusic ? demo.filter { settings.showsBusy || $0.state != .working }.map { ($0.brand, $0.state) } : []
        let marks = AgentMark.fitted(AgentMark.gathered(states, after: []), most: settings.showsSeveral ? AgentMark.most : 1)
        NowPlayingPicture(agents: marks.shown, rest: marks.rest, size: IslandPhoto.agentsSize)
            .animation(.easeOut(duration: 0.2), value: settings)
    }
}

/// What the dot's colors say.
struct AgentDotLegend: View {
    var body: some View {
        HStack(spacing: 18) {
            ForEach([AgentSession.State.working, .asks, .done, .failed], id: \.self) { state in
                HStack(spacing: 6) {
                    AgentDot(state: state, side: 8)
                    Text(verbatim: AgentStyle.name(state).localizedCapitalizedFirst)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .font(.callout)
        .foregroundStyle(SettingsPalette.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity)
    }
}

extension String {
    /// "at work" → "At work".
    var localizedCapitalizedFirst: String { prefix(1).localizedUppercase + dropFirst() }
}

/// The agents' rows under the open panel's widgets as the switches have them (AI Live Activities ▸ In the Open Notch): the panel's
/// lower part photographed with room for them, and the real rows of made-up agents on it.
struct AgentRowsPicture: View {
    let settings: AgentSettings

    @Environment(AppModel.self) private var model
    @Environment(\.settingsPictureScale) private var scale
    @Environment(\.settingsPictureRadius) private var radius
    @AppStorage(DesktopBackdropStyle.key) private var desktop: DesktopBackdropStyle = DesktopBackdropStyle.defaultStyle

    /// The panel's size on the photograph.
    nonisolated static let scale = IslandScale.compact
    /// What is photographed (`Scripts/settings-pictures.sh`): this much, the panel's bottom `margin` above its own.
    static let region = CGSize(width: 600, height: 200), margin: CGFloat = 14

    var body: some View {
        let taken = IslandPhoto.geometry[Self.scale.rawValue]
        let layout = IslandLayout(notch: taken.map { CGSize(width: $0.notchWidth, height: $0.notchHeight) } ?? AppModel.fallbackNotchSize, scale: Self.scale)
        let drawn = IslandPhoto.agentsSize, size = CGSize(width: drawn.width * scale, height: drawn.height * scale), k = size.width / Self.region.width
        let items = settings.showsRows ? AgentDemo.rows.map { LiveItem($0, settings, canOpen: true) } : []
        ZStack(alignment: .top) {
            if let photo = IslandPhoto.activity(.agentRows, desktop: desktop, style: model.preferences.glassStyle) {
                IslandPhoto(image: photo, size: drawn)
            } else {
                Color.black
            }
            LiveRows(items: items, height: layout.liveRowHeight)
                .foregroundStyle(.white)
                .environment(\.colorScheme, .dark)
                // The time stands still: a picture is not drawn again every second.
                .environment(\.isWidgetPreview, true)
                .frame(width: layout.panelSize.width - 2 * (IslandLayout.boardSideInset + layout.boardInset))
                .frame(width: Self.region.width, height: Self.region.height - Self.margin - IslandLayout.boardBottomInset, alignment: .bottom)
                .scaleEffect(k, anchor: .topLeading)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .allowsHitTesting(false)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(.rect(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Pictures of what can be shown, each with its own switch under it, sharing the row's width (as `PictureChoice`'s do, of which one is on).
struct PictureSwitches: View {
    struct Choice: Identifiable {
        let id: PictureActivity
        let title: String
        let isOn: Binding<Bool>
    }

    let choices: [Choice]

    @Environment(\.settingsIsOff) private var isOff

    /// The middle of an activity's photograph, as large as the pill in it needs.
    private static let drawn = CGSize(width: 144, height: 60)

    var body: some View {
        HStack(alignment: .top, spacing: SettingsForm.inset) {
            ForEach(choices) { choice in
                VStack(spacing: 0) {
                    FittedPicture(drawn: Self.drawn) {
                        ActivityPicture(activity: choice.id, size: Self.drawn) { MiniDesktop(width: Self.drawn.width, height: Self.drawn.height) { EmptyView() } }
                    }
                    .settingsGreyed(isOff || !choice.isOn.wrappedValue)
                    SettingsFolding(isFolded: isOff) {
                        HStack(spacing: 8) {
                            Text(verbatim: choice.title).lineLimit(1).minimumScaleFactor(0.8)
                                .opacity(choice.isOn.wrappedValue ? 1 : 0.5)
                            Toggle(choice.title, isOn: choice.isOn).labelsHidden()
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, SettingsForm.cardRadius - SettingsForm.inset - 10)
    }
}
