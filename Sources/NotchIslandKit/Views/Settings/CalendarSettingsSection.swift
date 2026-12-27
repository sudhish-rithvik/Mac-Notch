import SwiftUI

/// Live Activities ▸ Calendar: the notice before an event starts, with Join for a call (`MeetingWatch`).
struct CalendarSettingsSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var preferences = model.preferences
        let isOn = preferences.meetings.isOn
        Section("Calendar") {
            Toggle(isOn: Binding {
                isOn
            } set: { on in
                preferences.meetings.isOn = on
            }) {
                InfoLabel("Show events about to start", "The title and the time left, a few minutes before. A call on Zoom, Google Meet, Microsoft Teams, Webex, FaceTime and others has a Join button. All-day events and ones you declined are left out.")
            }
            SettingPictureRow { ActivityPicture(activity: .meeting) { MeetingPicture() } }
            Picker(selection: $preferences.meetings.lead) {
                ForEach(MeetingSettings.leads, id: \.self) { Text("\($0) min").tag($0) }
            } label: {
                InfoLabel("Shown before the start", "How early the notice comes. An event added later than that shows at once.")
            }
            .choiceBar()
            .settingsFolded(!isOn)
            // The widget goes by them too, so they stay with the notice off.
            if !model.calendar.calendars.isEmpty {
                LabeledContent {
                    CalendarsMenu(calendars: model.calendar.calendars, hidden: $preferences.meetings.hiddenCalendars)
                } label: {
                    InfoLabel("Calendars", "The calendars that count, here and in the Up Next widget. One you add later counts too.")
                }
            }
            Toggle(isOn: $preferences.meetings.callsOnly) {
                InfoLabel("Only events with a call", "Leaves out events without a link to join.")
            }
            .settingsFolded(!isOn)
            NoticeDuration(title: "Shown for", value: $preferences.meetings.duration, range: MeetingSettings.durations, step: 1)
                .settingsFolded(!isOn)
            Toggle(isOn: $preferences.meetings.showsCountdown) {
                InfoLabel("Keep the time left beside the notch", "For a call, after the notice: until you join, close it, or it has run for five minutes. Point at the time for Join.")
            }
            .settingsFolded(!isOn)
            SettingPictureRow { ActivityPicture(activity: .meetingTime) { EmptyView() } }
                .settingsFeature(isOn: preferences.meetings.showsCountdown)
                .settingsFolded(!isOn)
        }
        .settingsFeature(isOn: isOn)
    }
}

/// The calendars, each switched on or off in a menu that says how many are on.
private struct CalendarsMenu: View {
    let calendars: [CalendarInfo]
    @Binding var hidden: Set<String>

    var body: some View {
        let on = calendars.filter { !hidden.contains($0.id) }
        Menu {
            ForEach(calendars) { calendar in
                Toggle(calendar.title, isOn: Binding {
                    !hidden.contains(calendar.id)
                } set: { shown in
                    if shown { hidden.remove(calendar.id) } else { hidden.insert(calendar.id) }
                })
            }
        } label: {
            Text(on.count == calendars.count ? String(localized: "All") : on.count == 1 ? on[0].title : String(localized: "\(on.count) of \(calendars.count)"))
        }
        .fixedSize()
    }
}

/// The notice in miniature, where there is no photograph of it (tests, a bare `swift run`).
struct MeetingPicture: View {
    @Environment(\.settingsPictureScale) private var k

    var body: some View {
        MiniDesktop(width: 150, height: 56) {
            MiniIsland(width: 104, height: MiniMetrics.menuBar + 18) {
                HStack(spacing: 5 * k) {
                    Capsule().fill(.blue).frame(width: 1.5 * k, height: 10 * k)
                    Text("Design Review").font(.system(size: 6 * k, weight: .semibold))
                    Spacer(minLength: 2 * k)
                    Text("Join")
                        .font(.system(size: 6 * k, weight: .semibold))
                        .padding(.horizontal, 5 * k)
                        .padding(.vertical, 2 * k)
                        .background(MeetingStyle.join, in: .capsule)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 8 * k)
                .padding(.top, (MiniMetrics.menuBar + 3) * k)
            }
        }
    }
}
