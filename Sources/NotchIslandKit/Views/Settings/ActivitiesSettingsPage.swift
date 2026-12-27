import SwiftUI

/// Settings ▸ Live Activities: what comes to the notch by itself and what is kept there (files, a window), what is met most often first.
struct ActivitiesSettingsPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            levels
            // Desktop Macs have no battery, so there is nothing to tell about. (Read on its own:
            // the whole power state changed at every percent and redrew this page, kept unseen.)
            if model.power.hasBattery { battery }
            headphones
            shelf
            CalendarSettingsSection()
            timer
            LockScreenSettingsSection()
            questions
            anchor
        }
    }

    private var levels: some View {
        @Bindable var preferences = model.preferences
        let isOn = preferences.showLevelHUD
        return Section("Volume and Brightness") {
            Toggle(isOn: $preferences.showLevelHUD) {
                InfoLabel("Show volume and brightness", "As you change one, its level shows in the notch: under it, or only beside it.")
            }
            PictureChoice(options: LevelHUDStyle.allCases, selection: $preferences.levelStyle, title: \.title,
                          filling: IslandPhoto.activitySize) { style in
                ActivityPicture(activity: style == .banner ? .volumeBanner : .volumePill) { LevelStylePicture(style: style) }
            }
            .padding(.vertical, SettingsForm.cardRadius - SettingsForm.inset - 10)
            NoticeDuration(title: "Shown for", value: $preferences.levelDuration)
                .settingsFolded(!isOn)
            if isOn { AccessibilityNeeded() }
        }
        .settingsFeature(isOn: isOn)
    }

    private var battery: some View {
        @Bindable var preferences = model.preferences
        return Section("Battery") {
            Toggle(isOn: $preferences.showPowerAlerts) {
                InfoLabel("Show charging and low battery", "When the charger is connected or removed, when the battery is full, and at 20, 10 and 5 %.")
            }
            SettingPictureRow { ActivityPicture(activity: .power) { PowerPicture() } }
            NoticeDuration(title: "Shown for", value: $preferences.powerDuration)
                .settingsFolded(!preferences.showPowerAlerts)
        }
        .settingsFeature(isOn: preferences.showPowerAlerts)
    }

    private var headphones: some View {
        @Bindable var preferences = model.preferences
        return Section("AirPods and Headphones") {
            Toggle(isOn: $preferences.showAirPods) {
                InfoLabel("Show headphones connecting", "The picture, name and battery of your AirPods or other Bluetooth headphones as they connect.")
            }
            SettingPictureRow { ActivityPicture(activity: .airPods) { AirPodsPicture() } }
        }
        .settingsFeature(isOn: preferences.showAirPods)
    }

    private var timer: some View {
        @Bindable var preferences = model.preferences
        return Section("Timer and Stopwatch") {
            Toggle(isOn: $preferences.showTimer) {
                InfoLabel("Show the running time", "The time stands beside the notch. A timer that has ended shows there even with this off, until you have seen it.")
            }
            SettingPictureRow { ActivityPicture(activity: .timer) { EmptyView() } }
            // (A timer that ends tells of it with this off too, so its sound is not folded away.)
            Toggle(isOn: $preferences.timerSound) {
                InfoLabel("Play a sound when a timer ends", "The alert sound plays with the notice in the notch, also when the running time is not shown.")
            }
        }
        .settingsFeature(isOn: preferences.showTimer)
    }

    private var questions: some View {
        @Bindable var preferences = model.preferences
        let isOn = preferences.agents.apps
        return Section("Questions From Apps") {
            Toggle(isOn: Binding { isOn } set: { on in
                preferences.agents.apps = on
                // (macOS alone can allow it: its own window comes at once.)
                if on, !model.permissions.accessibilityTrusted { model.permissions.promptOrOpenAccessibilitySettings() }
            }) {
                InfoLabel("Show questions you might miss", "When an app or macOS asks something in a window behind others, or a notification waits for your approval, the notch says so and takes you there. It never answers for you and keeps nothing of it. Messages and mail are left out.")
            }
            SettingPictureRow { ActivityPicture(activity: .appQuestion, size: IslandPhoto.agentsSize) { AgentPicture() } }
            NoticeDuration(title: "Shown for", value: $preferences.agents.appsDuration, range: AgentSettings.durations, step: 1)
                .settingsFolded(!isOn)
            if isOn { AccessibilityNeeded() }
        }
        .settingsFeature(isOn: isOn)
    }

    private var shelf: some View {
        @Bindable var preferences = model.preferences
        let isOn = preferences.shelfEnabled
        return Section("Shelf") {
            Toggle(isOn: $preferences.shelfEnabled) {
                InfoLabel("Keep files in the notch", "Drop files, links, pictures or text on the notch, and drag them out or AirDrop them later. Right-click a file for more. Two or more PDFs picked with ⌘-click can be combined.")
            }
            Toggle(isOn: $preferences.shelfShowsCount) {
                InfoLabel("Show how many there are", "A tray and the number stand beside the closed notch. Point at them to open the shelf.")
            }
            .settingsFolded(!isOn)
            SettingPictureRow { ActivityPicture(activity: .shelf) { EmptyView() } }
                .settingsFeature(isOn: isOn && preferences.shelfShowsCount)
            Picker(selection: $preferences.shelfClearing) {
                ForEach(ShelfClearing.allCases) { Text($0.title).tag($0) }
            } label: {
                InfoLabel("Remove files", "When they leave the shelf by themselves. Your files stay where they are; only what was made from dropped text, links and pictures is deleted.")
            }
            .settingsFolded(!isOn)
            .onChange(of: preferences.shelfClearing) { model.clearExpiredShelfFiles() }
        }
        .settingsFeature(isOn: isOn)
    }

    private var anchor: some View {
        @Bindable var preferences = model.preferences
        let isOn = preferences.anchorEnabled
        return Section("Window Anchor") {
            Toggle(isOn: $preferences.anchorEnabled) {
                InfoLabel("Hold a window under the notch", "Keeps another app's window centred under the notch. Drag a window just under the notch, or use Anchor Front Window in Spotlight or the menu bar item. Drag it well away to release it.")
            }
            SettingPictureRow {
                AnchorPicture(size: preferences.anchorSize, screen: model.anchorScreenForSettings, onTop: false, isRaised: false)
            }
            AnchorSizePicker(size: $preferences.anchorSize)
                .settingsFolded(!isOn)
            if isOn { AccessibilityNeeded() }
        }
        .settingsFeature(isOn: isOn)
    }
}

/// Under a switch that does nothing without Accessibility: that it is missing, and the way to it.
struct AccessibilityNeeded: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if !model.permissions.accessibilityTrusted {
            LabeledContent {
                Button("Open System Settings") { model.permissions.promptOrOpenAccessibilitySettings() }
            } label: {
                StatusLabel(title: String(localized: "Accessibility access needed"), tone: .attention)
            }
        }
    }
}
