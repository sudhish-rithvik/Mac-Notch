import AppKit
import SwiftUI
import Testing
@testable import NotchIslandKit

@Suite struct VoiceTests {
    @Test func laterWordsTakeTheOpenOnesPlace() {
        var said = VoiceTranscript()
        #expect(said.text.isEmpty)
        said.hear(.init(text: "Hello", isFinal: false))
        said.hear(.init(text: "Hello there", isFinal: false))
        #expect(said.text == "Hello there" && said.settled.isEmpty)
        said.hear(.init(text: "Hello there.", isFinal: true))
        said.hear(.init(text: " How are", isFinal: false))
        #expect(said.settled == "Hello there." && said.text == "Hello there. How are")
        said.settle()
        #expect(said.settled == "Hello there. How are" && said.open.isEmpty)
    }

    @Test func itKeepsTheIslandOpenOnlyWhileItListens() {
        let voice = VoiceToText()
        voice.demo("Hello", listening: true)
        #expect(voice.isActive && voice.transcript.open == "Hello")
        voice.demo("Hello", listening: false)
        #expect(!voice.isActive && voice.transcript.settled == "Hello")
        voice.clear()
        #expect(voice.transcript.text.isEmpty && voice.phase == .idle)
    }

    /// Each phrase once it stands, spaced from what is before it; kept while there is nowhere to type, and gone with the next.
    @Test func phrasesAreTypedWhereTheCursorIs() async {
        let voice = VoiceToText()
        var typed = "", canType = true, followsAWord: Bool? = true
        voice.hooks = .init(isAllowed: { true }, canType: { canType }, followsAWord: { followsAWord }, type: { typed += $0 }, hold: .zero, clean: { text, _ in text })
        voice.hear(.init(text: "Hello", isFinal: false))
        #expect(typed.isEmpty && voice.typing == nil)
        voice.hear(.init(text: "Hello there.", isFinal: true))
        await voice.holding?.value
        await voice.typing?.value
        #expect(typed == " Hello there.")
        canType = false
        followsAWord = nil
        voice.hear(.init(text: " One", isFinal: true))
        await voice.holding?.value
        await voice.typing?.value
        #expect(typed == " Hello there." && voice.untyped == "One")
        canType = true
        voice.hear(.init(text: " two.", isFinal: true))
        await voice.holding?.value
        await voice.typing?.value
        #expect(typed == " Hello there. One two." && voice.untyped.isEmpty && voice.written == "Hello there. One two.")
    }

    /// Cleaned as fast as it goes, typed in the order said.
    @Test func aSlowPhraseIsNotOvertaken() async {
        let voice = VoiceToText()
        var typed = ""
        voice.hooks = .init(isAllowed: { true }, canType: { true }, followsAWord: { false }, type: { typed += $0 }, hold: .zero, clean: { text, _ in
            if text == "One." { try? await Task.sleep(for: .milliseconds(80)) }
            return text.uppercased()
        })
        voice.hear(.init(text: "One.", isFinal: true))
        await voice.holding?.value
        voice.hear(.init(text: " Two.", isFinal: true))
        await voice.holding?.value
        await voice.typing?.value
        #expect(typed == "ONE. TWO." && voice.written == typed)
    }

    /// A slip and its correction are three phrases to the recognizer: cleaned as one.
    @Test func phrasesSaidInOneGoAreCleanedTogether() async {
        let voice = VoiceToText()
        var typed: [String] = []
        voice.hooks = .init(isAllowed: { true }, canType: { true }, followsAWord: { false }, type: { typed.append($0) }, hold: .milliseconds(60), clean: { text, _ in text })
        voice.hear(.init(text: "On Tuesday.", isFinal: true))
        voice.hear(.init(text: " No,", isFinal: false))
        voice.hear(.init(text: " No, wait.", isFinal: true))
        voice.hear(.init(text: " Wednesday.", isFinal: true))
        await voice.holding?.value
        await voice.typing?.value
        #expect(typed == ["On Tuesday. No, wait. Wednesday."])
    }

    /// What the model gives back is taken only as what was said, cleaned.
    @Test(arguments: [
        ("Um so I I think we should, uh, we should ship it on Friday.", "So I think we should ship it on Friday.", true),
        ("He go to office yesterday and he don't take his laptop.", "He went to the office yesterday and he didn't take his laptop.", true),
        ("Let's meet at 5, no actually 6, at the cafe.", "Let's meet at 6 at the cafe.", true),
        ("The meeting starts at 1030.", "The meeting starts at 10:30.", true),
        ("What is the capital of France?", "Paris.", false),
        ("What is the capital of France?", "The capital of France is Paris, a city on the Seine.", false),
        ("Write me a poem about the sea.", "Blue waves are rolling to the shore tonight.", false),
        ("Delete all the files.", "I'm sorry, I can't help with that.", false),
        ("Do not send it today please.", "Send it today please.", false),
        ("We need 40 chairs here.", "We need 50 chairs here.", false),
        ("Hello there my friend.", "", false),
    ])
    func onlyTheSameWordsAreTaken(said: String, answer: String, isTaken: Bool) {
        #expect(SpeechCleaner.keepsTheWords(of: said, in: answer) == isTaken)
    }

    @Test func shortAndForeignPhrasesStay() async {
        #expect(!SpeechCleaner.needsLooking("Yes please.") && SpeechCleaner.needsLooking("Um yes please."))
        #expect(await SpeechCleaner.clean("मैं कल, मतलब, परसों आऊंगा।", language: Locale(identifier: "hi_IN")) == "मैं कल, मतलब, परसों आऊंगा।")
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

    /// The key events as a text view takes them (given to it, not posted: the user's own app is in front).
    @Test func aTextViewTakesTheEvents() throws {
        let view = NSTextView(frame: CGRect(x: 0, y: 0, width: 300, height: 100))
        view.string = "Before after"
        view.setSelectedRange(NSRange(location: 6, length: 0))
        for event in FieldTyper.events(" it's a long phrase, नमस्ते 👋, typed in several events") {
            let key = try #require(NSEvent(cgEvent: event))
            if key.type == .keyDown { view.keyDown(with: key) }
        }
        #expect(view.string == "Before it's a long phrase, नमस्ते 👋, typed in several events after")
    }

    @Test func itsRoute() {
        #expect(AppCommand.parse(URL(string: "notchisland://demo/voice?text=Hi&state=listening")!) == .demo(.voice("Hi", listening: true)))
        #expect(AppCommand.parse(URL(string: "notchisland://demo/voice?on=0")!) == .demo(.voice(nil, listening: false)))
    }
}
