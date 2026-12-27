import AVFoundation
import AppKit
import Observation

/// Home's Voice to Text: the microphone from the button's press until Stop, and what is said typed at the insertion point of
/// the app in front (asked for, Dec 27: not shown in the notch), a phrase at a time as the recognizer settles it
/// and `SpeechCleaner` has taken the fumbles out.
///
/// The microphone runs only while the panel shows the tile: the island stays open meanwhile (`isActive`), and closed, on
/// another page or locked it stops. The last dictation is kept for Copy until the next one, Clear or the app quits; it is
/// never stored or logged.
@Observable final class VoiceToText {
    enum Phase: Equatable {
        case idle, preparing, listening, finishing
        case failed(Problem)
    }

    enum Problem: Equatable { case noPermission, noAccessibility, noMicrophone, unavailable }

    private(set) var phase = Phase.idle
    private(set) var transcript = VoiceTranscript()
    /// What was typed, or was to be: the phrases cleaned.
    private(set) var written = ""
    /// Said, and nowhere to type it yet: it goes with the next phrase, or is left to Copy.
    private(set) var untyped = ""

    /// Where the words go, and whether macOS lets them.
    struct Hooks {
        var isAllowed: () -> Bool = { FieldTyper.isAllowed }
        var askToAllow: () -> Void = {}
        var canType: () -> Bool = { FieldTyper.canType() }
        var followsAWord: () -> Bool? = { FieldTyper.followsAWord() }
        var type: (String) -> Void = { FieldTyper.type($0) }
        /// A phrase that stands waits this long for more: "Tuesday. No, wait. Wednesday." is three to the recognizer, and
        /// only together can the slip be taken out. (Words still being made out come about once a second.)
        var hold: Duration = .seconds(1.2)
        var clean: @Sendable (String, Locale) async -> String = { await SpeechCleaner.clean($0, language: $1) }
    }
    @ObservationIgnored var hooks = Hooks()
    /// Something was typed since the button's press.
    @ObservationIgnored private var hasTyped = false
    /// Phrases that stand, waiting for what comes next (`Hooks.hold`).
    @ObservationIgnored private var held = ""
    @ObservationIgnored private(set) var holding: Task<Void, Never>?
    private static let most = 240
    /// The last phrase on its way to be typed, after those before it.
    @ObservationIgnored private(set) var typing: Task<Void, Never>?
    @ObservationIgnored private var language = Locale.current

    /// The island stays open for it.
    var isActive: Bool { phase == .preparing || phase == .listening }

    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var session: SpeechSession?
    @ObservationIgnored private var changeToken: (any NSObjectProtocol)?
    /// Bumped by each start and by whatever ends one: a late answer of an earlier one changes nothing.
    @ObservationIgnored private var run = 0

    func toggle() {
        switch phase {
        case .listening, .preparing: stop()
        case .finishing: break
        case .idle, .failed: start()
        }
    }

    func clear() {
        transcript = VoiceTranscript()
        (written, untyped, held) = ("", "", "")
        holding?.cancel()
        if case .failed = phase { phase = .idle }
    }

    func copy() {
        guard !written.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(written, forType: .string)
    }

    /// A piece of what is said; once it stands it is typed.
    func hear(_ piece: SpeechSession.Piece) {
        transcript.hear(piece)
        if piece.isFinal { held = VoiceTranscript.joined(held, piece.text) }
        holding?.cancel()
        guard !held.isEmpty else { return }
        // Going on without an end: not all of it at once.
        if piece.isFinal, held.count > Self.most { return writeHeld() }
        holding = Task { [weak self, hold = hooks.hold] in
            try? await Task.sleep(for: hold)
            if !Task.isCancelled { self?.writeHeld() }
        }
    }

    private func writeHeld() {
        holding?.cancel()
        holding = nil
        let text = held
        held = ""
        write(text)
    }

    private func write(_ text: String) {
        let text = VoiceTranscript.joined(text, "")
        guard !text.isEmpty else { return }
        typing = Task { [weak self, typing, language, clean = hooks.clean] in
            let cleaned = await clean(text, language)
            await typing?.value
            guard let self else { return }
            self.written = VoiceTranscript.joined(self.written, cleaned)
            self.type(cleaned)
        }
    }

    private func type(_ text: String) {
        let words = VoiceTranscript.joined(untyped, text)
        guard !words.isEmpty else { return }
        guard hooks.canType() else {
            untyped = words
            return
        }
        untyped = ""
        // Its own last phrase may not have arrived in the field yet: after that, always a space.
        hooks.type((hasTyped || hooks.followsAWord() ?? false ? " " : "") + words)
        hasTyped = true
    }

    /// Nothing more comes: the last words stand as they are.
    private func settle() {
        let last = transcript.open
        transcript.settle()
        held = VoiceTranscript.joined(held, last)
        writeHeld()
    }

    private func start() {
        guard hooks.isAllowed() else {
            phase = .failed(.noAccessibility)
            hooks.askToAllow()
            return
        }
        // Refused before: only System Settings changes it.
        if AVCaptureDevice.authorizationStatus(for: .audio) == .denied {
            phase = .failed(.noPermission)
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") { NSWorkspace.shared.open(url) }
            return
        }
        run += 1
        let run = run
        clear()
        phase = .preparing
        hasTyped = false
        Task { [weak self] in
            guard await AVCaptureDevice.requestAccess(for: .audio) else { return self?.fail(.noPermission, run) ?? () }
            guard let self, self.run == run else { return }
            do {
                let session = try await SpeechSession()
                guard self.run == run else { return await session.cancel() }
                guard try self.listen(session) else {
                    await session.cancel()
                    return self.fail(.noMicrophone, run)
                }
                self.phase = .listening
                self.language = session.language
                SpeechCleaner.prewarm(for: session.language)
                Log.app.notice("voice: listening")
                try await session.pieces { [weak self] piece in
                    if self?.run == run { self?.hear(piece) }
                }
                await self.ended(run)
            } catch {
                Log.app.error("voice: \((error as NSError).domain, privacy: .public) \((error as NSError).code)")
                self.fail(.unavailable, run)
            }
        }
    }

    /// The microphone's sound into `session`; false: there is none.
    private func listen(_ session: SpeechSession) throws -> Bool {
        let engine = AVAudioEngine(), format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { return false }
        // On the sound's own thread.
        engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: format) { @Sendable buffer, time in session.feed(buffer, at: time) }
        self.engine = engine
        self.session = session
        engine.prepare()
        try engine.start()
        // Another microphone (headphones put in or taken off) stops the engine: what was said is kept.
        changeToken = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if self?.engine?.isRunning == false { self?.stop() } }
        }
        return true
    }

    /// Stop, or the tile gone from the screen.
    func stop() {
        guard isActive else { return }
        silence()
        guard let session else {
            // Not begun yet: its start finds itself overtaken.
            run += 1
            phase = .idle
            return
        }
        self.session = nil
        phase = .finishing
        let run = run
        Task { [weak self] in
            do { try await session.finish() } catch { self?.fail(.unavailable, run) }
        }
    }

    private func silence() {
        if let changeToken { NotificationCenter.default.removeObserver(changeToken) }
        changeToken = nil
        guard let engine else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        self.engine = nil
        Log.app.notice("voice: microphone off")
    }

    private func ended(_ run: Int) async {
        guard run == self.run else { return }
        silence()
        session = nil
        settle()
        phase = .finishing
        await typing?.value
        guard run == self.run else { return }
        phase = .idle
    }

    private func fail(_ problem: Problem, _ run: Int) {
        guard run == self.run else { return }
        self.run += 1
        silence()
        if let session { Task { await session.cancel() } }
        session = nil
        settle()
        phase = .failed(problem)
    }

    /// `demo/voice`: the tile as it is with these words, the microphone untouched; nil: as it was at the start.
    func demo(_ text: String?, listening: Bool) {
        guard engine == nil, phase != .preparing, phase != .finishing else { return }
        run += 1
        transcript = VoiceTranscript()
        (written, untyped) = (listening ? "" : text ?? "", "")
        if let text { transcript.hear(.init(text: text, isFinal: !listening)) }
        phase = listening && text != nil ? .listening : .idle
    }
}

/// What was said: the words that stand, and the last ones, still being made out.
nonisolated struct VoiceTranscript: Equatable, Sendable {
    private(set) var settled = ""
    private(set) var open = ""

    var text: String { Self.joined(settled, open) }

    mutating func hear(_ piece: SpeechSession.Piece) {
        if piece.isFinal {
            settled = Self.joined(settled, piece.text)
            open = ""
        } else {
            open = piece.text
        }
    }

    /// Nothing more comes: the last words stand as they are.
    mutating func settle() {
        settled = text
        open = ""
    }

    static func joined(_ a: String, _ b: String) -> String {
        let a = a.trimmingCharacters(in: .whitespacesAndNewlines), b = b.trimmingCharacters(in: .whitespacesAndNewlines)
        return a.isEmpty ? b : b.isEmpty ? a : a + " " + b
    }
}
