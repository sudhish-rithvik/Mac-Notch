import SwiftUI

/// Music ▸ Lyrics: the words of the song that plays (`LyricsCenter`). What is sent for them, and where to, is said on
/// the page itself, not behind its ⓘ.
struct LyricsSettingsSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var preferences = model.preferences
        let isPlaying = preferences.showNowPlaying, isOn = isPlaying && preferences.lyrics.isOn
        Section {
            Toggle(isOn: $preferences.lyrics.isOn) {
                InfoLabel("Show lyrics", "The words of the song, line by line as they are sung. The Lyrics widget has all of them: scroll, or click a line to play from there. Now Playing can show them too, with Lyrics switched on in its settings. Not every song has them.")
            }
            .disabled(!isPlaying)
            Toggle(isOn: $preferences.lyrics.underNotch) {
                InfoLabel("Under the closed notch", "The line being sung stands under the notch while the island is closed. Off, lyrics are only in the widgets.")
            }
            .settingsFolded(!isOn)
            SettingPictureRow { ActivityPicture(activity: .lyrics) { EmptyView() } }
                .settingsFeature(isOn: isOn && preferences.lyrics.underNotch)
            Toggle(isOn: $preferences.lyrics.inBrowsers) {
                InfoLabel("Songs in browsers too", "A browser does not say what is music, so the name of any video from half a minute to a quarter of an hour long is looked up as well.")
            }
            .settingsFolded(!isOn)
        } header: {
            Text("Lyrics")
        } footer: {
            Text("To find the words, the song's title, artist and length are sent to lrclib.net, a free library. Like any website, it sees your internet address. While this is off, nothing is sent.")
        }
        .settingsFeature(isOn: isOn)
    }
}
