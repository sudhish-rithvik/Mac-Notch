import AVFoundation
import AppKit
import Observation

/// Home's Voice to Text: the microphone from the button's press until Stop, and what is said typed at the insertion point of
/// the app in front (asked for, Dec 27: not shown in the notch), a phrase at a time as the recognizer settles it.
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
    /// Said, and nowhere to type it yet: it goes with the next phrase, or is left to Copy.
    private(set) var untyped = ""

    /// Where the words go, and whether macOS lets them.
    struct Hooks {
        var isAllowed: () -> Bool = { FieldTyper.isAllowed }
        var askToAllow: () -> Void = {}
        var canType: () -> Bool = { FieldTyper.canType() }
        var followsAWord: () -> Bool? = { FieldTyper.followsAWord() }
        var type: (String) -> Void = { FieldTyper.type($0) }
    }
    @ObservationIgnored var hooks = Hooks()
    /// Something was typed since the button's press.
    @ObservationIgnored private var hasTyped = false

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
        untyped = ""
        if case .failed = phase { phase = .idle }
    }

    func copy() {
        guard !transcript.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(transcript.text, forType: .string)
    }

    /// A piece of what is said; once it stands it is typed.
    func hear(_ piece: SpeechSession.Piece) {
        transcript.hear(piece)
        if piece.isFinal { type(piece.text) }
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
        type(last)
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
        phase = .preparing
        clear()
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
                Log.app.notice("voice: listening")
                try await session.pieces { [weak self] piece in
                    if self?.run == run { self?.hear(piece) }
                }
                self.ended(run)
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

    private func ended(_ run: Int) {
        guard run == self.run else { return }
        silence()
        session = nil
        settle()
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
        untyped = ""
        if let text { transcript.hear(.init(text: text, isFinal: !listening)) }
        phase = listening && text != nil ? .listening : .idle
    }
}

/// What was said: the words that stand, and the last ones, still being made out.
nonisolated struct VoiceTranscript: Equatable, Sendable {
    private(set) var settled = ""
    private(set) var open = ""

    var text: String { Self.joined(settled, open) }
    var isEmpty: Bool { text.isEmpty }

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
