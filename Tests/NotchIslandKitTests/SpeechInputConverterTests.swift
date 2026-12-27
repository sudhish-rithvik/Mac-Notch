import AVFoundation
import Testing
@testable import NotchIslandKit

/// macOS 26's way of giving the recognizer its sound (macOS 27 has its own).
struct SpeechInputConverterTests {
    @Test(arguments: [44_100.0, 48_000]) func aSecondStaysASecondAndKeepsItsTone(rate: Double) throws {
        let from = try #require(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false))
        let to = try #require(AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true))
        let converter = ResamplingInputConverter(to: to)
        var heard: [Int16] = []
        let chunk = Int(rate / 10)
        func take(_ buffer: AVAudioPCMBuffer) throws {
            #expect(buffer.format == to)
            let samples = try #require(buffer.int16ChannelData)
            heard += UnsafeBufferPointer(start: samples[0], count: Int(buffer.frameLength))
        }
        for part in 0..<10 {
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: from, frameCapacity: AVAudioFrameCount(chunk)))
            buffer.frameLength = AVAudioFrameCount(chunk)
            let samples = try #require(buffer.floatChannelData)
            for i in 0..<chunk { samples[0][i] = Float(0.5 * sin(2 * .pi * 440 * Double(part * chunk + i) / rate)) }
            for input in try converter.convert(buffer, at: nil) { try take(input.buffer) }
        }
        for input in try converter.flush() { try take(input.buffer) }
        #expect(abs(heard.count - 16_000) < 100)
        // Every half-wave of 440 Hz is about 18 samples; a gap or a click at a seam makes one longer or shorter.
        // (The first and last few samples are the filter's own ringing.)
        let middle = heard.dropFirst(100).dropLast(100)
        let crossings = middle.indices.dropLast().filter { (middle[$0] < 0) != (middle[$0 + 1] < 0) }
        #expect(crossings.count > 850)
        #expect(zip(crossings, crossings.dropFirst()).allSatisfy { (17...20).contains($1 - $0) })
    }
}
