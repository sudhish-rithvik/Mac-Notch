import SwiftUI

/// Settings ▸ Music: what is playing beside the notch, a new song's title, the lyrics, and the bars that move with the music.
struct MusicSettingsPage: View {
    @Environment(AppModel.self) private var model
    @State private var widthDraft: Double?
    @State private var titleSizeDraft: Double?

    /// "−10 %", "Usual", "+20 %".
    private static func change(_ value: Double) -> String {
        let percent = Int(((value - 1) * 100).rounded())
        return percent == 0 ? String(localized: "Usual") : percent < 0 ? "−\(-percent) %" : "+\(percent) %"
    }

    var body: some View {
        Form {
            // What is looked for most comes first. Each section alike: the switch, its picture, then its options. Off, it is grey and its options
            // are folded away; the ones that need Now Playing with it.
            nowPlaying
            newSong
            LyricsSettingsSection()
            bars
        }
    }

    private var nowPlaying: some View {
        @Bindable var preferences = model.preferences
        let isOn = preferences.showNowPlaying
        return Section {
            Toggle(isOn: $preferences.showNowPlaying) {
                InfoLabel("Show what's playing", "While something plays, its cover and moving bars stand beside the notch, and the open island has the playback controls.")
            }
            SettingPictureRow { NowPlayingPicture(width: widthDraft ?? preferences.nowPlayingWidth) }
            Toggle(isOn: $preferences.showWebMedia) {
                InfoLabel("Videos and browsers", "Also what plays in Safari, Chrome and other browsers, and in players such as QuickTime or IINA. Off, only apps such as Music and Spotify show.")
            }
            .settingsFolded(!isOn)
            Toggle(isOn: $preferences.listenAgain) {
                InfoLabel("Listen Again when nothing plays", "Instead of Nothing Playing, the Now Playing widget shows the song last played in Music. Listen Again opens Music at that song, without playing it.")
            }
            .settingsFolded(!isOn)
            LabeledContent {
                ValueSlider(value: preferences.nowPlayingWidth, range: Preferences.nowPlayingWidthRange, step: 0.01,
                            format: Self.change, draft: $widthDraft) { preferences.nowPlayingWidth = $0 }
            } label: {
                InfoLabel("Distance from the notch", "How far out the cover and the bars stand.")
            }
            .settingsFolded(!isOn)
        } header: {
            Text("Now Playing")
        } footer: {
            if !isOn { Text("New Song, Lyrics and Music Bars need this to be on.") }
        }
        .settingsFeature(isOn: isOn)
    }

    private var newSong: some View {
        @Bindable var preferences = model.preferences
        let isPlaying = preferences.showNowPlaying, isOn = isPlaying && preferences.trackTitle
        return Section("New Song") {
            Toggle(isOn: $preferences.trackTitle) {
                InfoLabel("Show the title of a new song", "As the next song or video starts, its title comes out of the notch for a moment, in the colour of its cover. Details adds the artist and the album.")
            }
            .disabled(!isPlaying)
            PictureChoice(options: TrackTitleStyle.allCases, selection: $preferences.trackTitleStyle, title: \.title,
                          filling: IslandPhoto.activitySize) { style in
                TrackTitlePicture(size: titleSizeDraft ?? preferences.trackTitleSize,
                                  duration: preferences.trackTitleDuration, style: style)
            }
            .padding(.vertical, SettingsForm.cardRadius - SettingsForm.inset - 10)
            Toggle(isOn: $preferences.trackTitleBrowsers) {
                InfoLabel("Videos and browsers too", "Also what plays in Safari, Chrome and other browsers. Off, only apps such as Music and Spotify show a new title.")
            }
            .settingsFolded(!isOn)
            NoticeDuration(title: "Shown for", value: $preferences.trackTitleDuration)
                .settingsFolded(!isOn)
            LabeledContent {
                ValueSlider(value: preferences.trackTitleSize, range: Preferences.trackTitleSizeRange, step: 0.01,
                            format: Self.change, draft: $titleSizeDraft) { preferences.trackTitleSize = $0 }
            } label: {
                InfoLabel("Size", "How large the title is.")
            }
            .settingsFolded(!isOn)
            Toggle(isOn: $preferences.trackTitleQuietsMusic) {
                InfoLabel("Turn off Music's own notification", "Music can announce every song too. This turns that off, so no song shows twice. Switched off, Music's setting is back as it was.")
            }
            .settingsFolded(!isOn)
        }
        .settingsFeature(isOn: isOn)
    }

    private var bars: some View {
        @Bindable var preferences = model.preferences
        let isOn = preferences.showNowPlaying
        return Section("Music Bars") {
            SettingPictureRow { MusicBarsPicture() }
            Picker(selection: $preferences.musicBars) {
                ForEach(MusicBarsStyle.allCases) { Text($0.title).tag($0) }
            } label: {
                InfoLabel("On battery", "Follow the Music: the bars listen to what your Mac plays. Nothing is recorded or kept; macOS shows a purple dot meanwhile. Animation: they move by themselves, which uses the least energy.")
            }
            .choiceBar()
            .settingsFolded(!isOn)
            Picker(selection: $preferences.musicBarsOnPower) {
                ForEach(MusicBarsStyle.allCases) { Text($0.title).tag($0) }
            } label: {
                InfoLabel("On the charger", "The same choice while your Mac is plugged in. A Mac without a battery always goes by this one.")
            }
            .choiceBar()
            .settingsFolded(!isOn)
            Toggle(isOn: $preferences.musicBarsContinuousOnPower) {
                InfoLabel("Follow more closely on the charger", "The bars listen every two seconds instead of every eight, so they keep up with the music better.")
            }
            .settingsFolded(!isOn || preferences.musicBarsOnPower != .followMusic)
        }
        .settingsFeature(isOn: isOn)
    }
}
