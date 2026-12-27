import AppKit
import SwiftUI
import Testing
@testable import NotchIslandKit

@Suite struct VoiceTests {
    @Test func laterWordsTakeTheOpenOnesPlace() {
        var said = VoiceTranscript()
        #expect(said.isEmpty)
        said.hear(.init(text: "Hello", isFinal: false))
        said.hear(.init(text: "Hello there", isFinal: false))
        #expect(said.text == "Hello there" && said.settled.isEmpty)
        said.hear(.init(text: "Hello there.", isFinal: true))
        said.hear(.init(text: " How are", isFinal: false))
        #expect(said.settled == "Hello there." && said.text == "Hello there. How are")
        said.settle()
        #expect(said.settled == "Hello there. How are" && said.open.isEmpty)
    }

    @Test func musicHasThreeQuartersAndVoiceTheRest() {
        let board = FixedIslandLayout.home, voice = FixedIslandLayout.voice
        #expect(board.widgets.map(\.frame) == [GridRect(column: 0, row: 0, width: 9, height: 3)])
        #expect(voice.maxColumn == board.grid.columns && voice.maxRow == board.grid.rows && !board.widgets[0].frame.intersects(voice))
    }

    @Test func itKeepsTheIslandOpenOnlyWhileItListens() {
        let voice = VoiceToText()
        voice.demo("Hello", listening: true)
        #expect(voice.isActive && voice.transcript.open == "Hello")
        voice.demo("Hello", listening: false)
        #expect(!voice.isActive && voice.transcript.settled == "Hello")
        voice.clear()
        #expect(voice.transcript.isEmpty && voice.phase == .idle)
    }

    /// Each phrase once it stands, spaced from what is before it; kept while there is nowhere to type, and gone with the next.
    @Test func phrasesAreTypedWhereTheCursorIs() {
        let voice = VoiceToText()
        var typed = "", canType = true, followsAWord: Bool? = true
        voice.hooks = .init(isAllowed: { true }, canType: { canType }, followsAWord: { followsAWord }, type: { typed += $0 })
        voice.hear(.init(text: "Hello", isFinal: false))
        #expect(typed.isEmpty)
        voice.hear(.init(text: "Hello there.", isFinal: true))
        #expect(typed == " Hello there.")
        canType = false
        followsAWord = nil
        voice.hear(.init(text: " One", isFinal: true))
        #expect(typed == " Hello there." && voice.untyped == "One")
        canType = true
        voice.hear(.init(text: " two.", isFinal: true))
        #expect(typed == " Hello there. One two." && voice.untyped.isEmpty && voice.transcript.text == "Hello there. One two.")
    }

    @Test func itAsksForAccessibilityBeforeTheMicrophone() {
        let voice = VoiceToText()
        var asked = 0
        voice.hooks = .init(isAllowed: { false }, askToAllow: { asked += 1 })
        voice.toggle()
        #expect(asked == 1 && voice.phase == .failed(.noAccessibility) && !voice.isActive)
    }

    @Test func eventsHoldWholeCharactersAndNoReturn() {
        let text = String(repeating: "a", count: 19) + "👨‍👩‍👧é\nनमस्ते"
        let parts = FieldTyper.parts(text)
        #expect(parts.map { String(decoding: $0, as: UTF16.self) }.joined() == text.replacingOccurrences(of: "\n", with: " "))
        #expect(parts[0].count == 19 && parts.allSatisfy { $0.count <= 20 } && FieldTyper.parts("").isEmpty)
        #expect(FieldTyper.isElsewhere(role: "AXList") && !FieldTyper.isElsewhere(role: "AXTextArea") && !FieldTyper.isElsewhere(role: nil))
    }

    @Test func itsRoute() {
        #expect(AppCommand.parse(URL(string: "notchisland://demo/voice?text=Hi&state=listening")!) == .demo(.voice("Hi", listening: true)))
        #expect(AppCommand.parse(URL(string: "notchisland://demo/voice?on=0")!) == .demo(.voice(nil, listening: false)))
    }
}

/// Home with Voice to Text as it waits, listens, has written and was refused: `NI_INSPECT=<folder> Scripts/test.sh --filter
/// VoicePictures` to look at them. Without it, only that they are drawn.
@MainActor struct VoicePictures {
    @Test func home() throws {
        let long = "Remind me to send the design review notes to the team tomorrow morning. The meeting starts at 10:30, so ask everyone to read them before that and to bring their questions."
        for (name, text, listening) in [("idle", nil, false), ("listening", "Remind me to send the design review", true), ("done", long, false)] as [(String, String?, Bool)] {
            let model = AppModel()
            model.voice.demo(text, listening: listening)
            let grid = FixedIslandLayout.home.grid, size = CGSize(width: 620, height: 170)
            let geometry = WidgetBoardGeometry(size: size, grid: grid)
            let music = geometry.frame(for: FixedIslandLayout.home.widgets[0].frame), voice = geometry.frame(for: FixedIslandLayout.voice)
            let corners = RectangleCornerRadii(topLeading: 22, bottomLeading: 22, bottomTrailing: 22, topTrailing: 22)
            let view = ZStack(alignment: .topLeading) {
                IslandWidgetView(widget: FixedIslandLayout.home.widgets[0], size: music.size)
                    .frame(width: music.width, height: music.height).offset(x: music.minX, y: music.minY)
                    .environment(\.isWidgetPreview, true).environment(\.isWidgetSample, true).environment(\.widgetSampleSong, SampleSong.item)
                VoiceTile(size: voice.size, corners: corners)
                    .background(.white.opacity(0.08), in: .rect(cornerRadius: 22))
                    .offset(x: voice.minX, y: voice.minY)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .padding(12).background(.black).foregroundStyle(.white)
            .environment(model).environment(\.widgetRenderMode, .canvas).environment(\.colorScheme, .dark)
            let host = NSHostingView(rootView: view)
            host.frame = CGRect(origin: .zero, size: host.fittingSize)
            host.layoutSubtreeIfNeeded()
            let picture = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: picture)
            guard let folder = ProcessInfo.processInfo.environment["NI_INSPECT"] else { continue }
            try picture.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: folder).appending(path: "voice-\(name).png"))
        }
    }
}
