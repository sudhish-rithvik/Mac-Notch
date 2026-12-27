import AVFoundation
import Foundation
import Speech

/// One stretch of speech turned into text by macOS's own recognizer, on this Mac: no sound and no word leaves it.
/// (macOS may first fetch the language's model from Apple, once.)
nonisolated final class SpeechSession: @unchecked Sendable {
    struct Piece: Sendable, Equatable {
        var text: String
        /// Will not be heard differently any more; until then the next piece takes its place.
        var isFinal: Bool
    }

    enum Failure: Error { case noLanguage, noFormat }

    /// What it listens in.
    let language: Locale
    private let transcriber: SpeechTranscriber
    private let analyzer: SpeechAnalyzer
    /// Used by one thread at a time: the sound's while it runs, then `finish`'s.
    private let converter: any SpeechInputConverter
    private let input: AsyncStream<AnalyzerInput>.Continuation

    /// Ready to be fed. The user's own language, else English.
    init(locale: Locale = .current) async throws {
        var language = await SpeechTranscriber.supportedLocale(equivalentTo: locale)
        if language == nil { language = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US")) }
        guard SpeechTranscriber.isAvailable, let language else { throw Failure.noLanguage }
        self.language = language
        transcriber = SpeechTranscriber(locale: language, transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
        if let download = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) { try await download.downloadAndInstall() }
        analyzer = SpeechAnalyzer(modules: [transcriber])
        if #available(macOS 27.0, *) {
            converter = SystemInputConverter(converter: try await AnalyzerInputConverter.converter(compatibleWith: [transcriber]))
        } else {
            guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else { throw Failure.noFormat }
            converter = ResamplingInputConverter(to: format)
        }
        let (stream, input) = AsyncStream.makeStream(of: AnalyzerInput.self)
        self.input = input
        try await analyzer.start(inputSequence: stream)
    }

    func feed(_ buffer: AVAudioPCMBuffer, at time: AVAudioTime? = nil) {
        guard let converted = try? converter.convert(buffer, at: time) else { return }
        for part in converted { input.yield(part) }
    }

    /// Each piece as it is heard; returns once `finish` is through.
    func pieces(_ heard: @MainActor (Piece) -> Void) async throws {
        for try await result in transcriber.results {
            await heard(Piece(text: String(result.text.characters), isFinal: result.isFinal))
        }
    }

    /// No more sound: the last words are made final.
    func finish() async throws {
        for part in (try? converter.flush()) ?? [] { input.yield(part) }
        input.finish()
        try await analyzer.finalizeAndFinishThroughEndOfInput()
    }

    func cancel() async {
        input.finish()
        await analyzer.cancelAndFinishNow()
    }
}
