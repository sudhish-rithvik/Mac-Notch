import SwiftUI

/// General ▸ Displays: which screen the island lives on and the notice a monitor plugged in
/// brings; ▸ Screens Without a Notch: the line that stands for the island at rest there.
struct DisplaysSettingsSection: View {
    @Environment(AppModel.self) private var model
    @State private var lengthDraft: Double?
    @State private var thicknessDraft: Double?
    @State private var opacityDraft: Double?

    var body: some View {
        @Bindable var preferences = model.preferences
        let choices = model.displayChoices(includesAutomatic: true)
        Section("Displays") {
            Picker(selection: Binding {
                IslandScreenPicker.selection(in: choices, current: preferences.islandScreen)
            } set: { preferences.islandScreen = $0 }) {
                ForEach(choices, id: \.self) { choice in
                    Text(choice.title).tag(choice)
                }
            } label: {
                InfoLabel("Show the island on", "Automatic picks the MacBook's own screen, or the one with the menu bar. A monitor you pick is used while it is connected. The island moves once Settings closes.")
            }
            // Up to four fit side by side; more monitors make a menu.
            .modifier(ChoiceBarUpTo(count: choices.count, limit: 4))
            Toggle(isOn: $preferences.displayNotice) {
                InfoLabel("Ask when a display is connected", "A notice in the notch shows your screens: pick the one the island goes to.")
            }
            SettingPictureRow { ActivityPicture(activity: .displays) { EmptyView() } }
                .settingsFeature(isOn: preferences.displayNotice)
            NoticeDuration(title: "Shown for", value: $preferences.displayNoticeDuration,
                           range: Preferences.displayNoticeRange, step: 1)
                .settingsFolded(!preferences.displayNotice)
        }
        Section("Screens Without a Notch") {
            Toggle(isOn: $preferences.restLine.isShown) {
                InfoLabel("Show where the island is", "A faint line at the top of a monitor, or of a MacBook without a notch, while the island rests.")
            }
            // The line as the sliders below have it, while they are dragged too.
            SettingPictureRow {
                RestLinePicture(line: RestLine(isShown: preferences.restLine.isShown,
                                               length: lengthDraft ?? preferences.restLine.length,
                                               thickness: thicknessDraft ?? preferences.restLine.thickness,
                                               opacity: opacityDraft ?? preferences.restLine.opacity))
            }
            LabeledContent {
                ValueSlider(value: preferences.restLine.opacity, range: RestLine.opacityRange, step: 0.05,
                            format: { IslandFormat.percent($0) }, draft: $opacityDraft) { preferences.restLine.opacity = $0 }
            } label: {
                InfoLabel("Visibility", "How clearly the line shows. Low, it is barely there.")
            }
            .settingsFolded(!preferences.restLine.isShown)
            LabeledContent {
                ValueSlider(value: preferences.restLine.length, range: RestLine.lengthRange, step: 2,
                            format: { "\(Int($0)) pt" }, draft: $lengthDraft) { preferences.restLine.length = $0 }
            } label: {
                InfoLabel("Length", "How long the line is.")
            }
            .settingsFolded(!preferences.restLine.isShown)
            LabeledContent {
                ValueSlider(value: preferences.restLine.thickness, range: RestLine.thicknessRange, step: 0.5,
                            format: { $0.formatted(.number.precision(.fractionLength(1))) + " pt" },
                            draft: $thicknessDraft) { preferences.restLine.thickness = $0 }
            } label: {
                InfoLabel("Thickness", "How thick the line is.")
            }
            .settingsFolded(!preferences.restLine.isShown)
        }
        .settingsFeature(isOn: preferences.restLine.isShown)
    }
}

/// The choice bar while the choices fit in one, else the system's menu.
private struct ChoiceBarUpTo: ViewModifier {
    let count: Int
    let limit: Int

    func body(content: Content) -> some View {
        if count <= limit {
            content.choiceBar()
        } else {
            content.pickerStyle(.menu)
        }
    }
}
