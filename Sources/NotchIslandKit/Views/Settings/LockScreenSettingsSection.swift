import SwiftUI

/// Live Activities ▸ Lock Screen: the notch while the Mac is locked (`LockScreenNotch`).
struct LockScreenSettingsSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var preferences = model.preferences
        let isOn = preferences.lockScreen.isOn, isAvailable = OwnSpace.isAvailable
        Section("Lock Screen") {
            Toggle(isOn: $preferences.lockScreen.isOn) {
                InfoLabel("Show on the Lock Screen", "While the Mac is locked, the notch shows only what you pick here, never files, events, messages or searches. Anyone at the Mac can see it and use the song's controls without unlocking.")
            }
            .disabled(!isAvailable)
            if !isAvailable {
                StatusLabel(title: String(localized: "Not available on this version of macOS"), tone: .neutral)
            }
            PictureSwitches(choices: [
                .init(id: .lockScreen, title: String(localized: "Song"), isOn: $preferences.lockScreen.showsSong),
                .init(id: .lockScreenTimer, title: String(localized: "Timer"), isOn: $preferences.lockScreen.showsTimer),
                .init(id: .lockScreenCharge, title: String(localized: "Charging"), isOn: $preferences.lockScreen.showsCharge),
            ])
        }
        .settingsFeature(isOn: isOn)
    }
}
