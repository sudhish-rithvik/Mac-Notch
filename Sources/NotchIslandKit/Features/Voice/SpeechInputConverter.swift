import AVFoundation
import Speech

/// The microphone's sound in the form the recognizer takes.
nonisolated protocol SpeechInputConverter {
    func convert(_ buffer: AVAudioPCMBuffer, at time: AVAudioTime?) throws -> [AnalyzerInput]
    /// What the conversion still held back.
    func flush() throws -> [AnalyzerInput]
}

/// macOS 27's own.
@available(macOS 27.0, *)
nonisolated struct SystemInputConverter: SpeechInputConverter {
    let converter: AnalyzerInputConverter
    func convert(_ buffer: AVAudioPCMBuffer, at time: AVAudioTime?) throws -> [AnalyzerInput] { try converter.convert(buffer, at: time) }
    func flush() throws -> [AnalyzerInput] { try converter.flush() }
}

/// The same on macOS 26, which has none: `AVAudioConverter`, made again when the sound's format changes. Used by one thread at a time.
nonisolated final class ResamplingInputConverter: SpeechInputConverter {
    private let format: AVAudioFormat
    private var converter: AVAudioConverter?

    init(to format: AVAudioFormat) { self.format = format }

    func convert(_ buffer: AVAudioPCMBuffer, at time: AVAudioTime?) throws -> [AnalyzerInput] {
        guard buffer.frameLength > 0 else { return [] }
        if converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: format)
            // No made-up silence before the first sound.
            converter?.primeMethod = .none
        }
        return try run(buffer)
    }

    func flush() throws -> [AnalyzerInput] { try run(nil) }

    private func run(_ buffer: AVAudioPCMBuffer?) throws -> [AnalyzerInput] {
        guard let converter else { return [] }
        let frames = Double(buffer?.frameLength ?? 4096) * format.sampleRate / converter.inputFormat.sampleRate
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames.rounded(.up)) + 64) else { return [] }
        nonisolated(unsafe) var next = buffer
        let ends = buffer == nil
        var failure: NSError?
        converter.convert(to: output, error: &failure) { _, status in
            guard let given = next else {
                status.pointee = ends ? .endOfStream : .noDataNow
                return nil
            }
            next = nil
            status.pointee = .haveData
            return given
        }
        if let failure { throw failure }
        return output.frameLength > 0 ? [AnalyzerInput(buffer: output)] : []
    }
}
