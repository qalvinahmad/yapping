import AVFoundation
import XCTest
import YappingCore

@testable import YappingPlatform

final class PlatformTests: XCTestCase {
    /// Tone with a silent gap at `gap` seconds.
    private func makeAudio(seconds: Double, gap: Double) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(UUID().uuidString).wav")
        let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!
        let frames = AVAudioFrameCount(seconds * 16000)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        for i in 0 ..< Int(frames) {
            let t = Double(i) / 16000
            buffer.floatChannelData![0][i] = abs(t - gap) < 0.2 ? 0 : Float(sin(t * 2764) * 0.5)
        }
        try AVAudioFile(
            forWriting: url, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000,
                AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
            ]
        ).write(from: buffer)
        return url
    }

    func testShortAudioIsNotSplit() throws {
        let url = try makeAudio(seconds: 3, gap: 1)
        XCTAssertEqual(try AudioSplitter.split(url), [url])
    }

    func testSplitsAtTheSilenceWithoutLosingAudio() throws {
        let url = try makeAudio(seconds: 17, gap: 8)
        let parts = try AudioSplitter.split(url, maxSeconds: 10, searchSeconds: 4)
        let lengths = try parts.map { Double(try AVAudioFile(forReading: $0).length) / 16000 }
        XCTAssertEqual(lengths.count, 2)
        XCTAssertEqual(lengths[0], 8, accuracy: 0.25)
        XCTAssertEqual(lengths.reduce(0, +), 17, accuracy: 0.01)
    }

    func testLevelIsNormalized() {
        XCTAssertEqual(VoiceRecorder.normalized(decibels: -160), 0)
        XCTAssertEqual(VoiceRecorder.normalized(decibels: 0), 1)
    }

    /// Runs only where Apple's English dictation model is already installed.
    func testOnDeviceTranscription() async throws {
        guard await AppleSpeechStt.onDeviceStatus(language: "en") == .installed else {
            throw XCTSkip("English dictation model not installed")
        }
        #if os(macOS)
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("\(UUID().uuidString).wav")
            let say = Process()
            say.executableURL = URL(fileURLWithPath: "/usr/bin/say")
            say.arguments = [
                "-v", "Samantha", "-o", url.path, "--data-format=LEI16@16000",
                "Please send the concrete report tomorrow morning",
            ]
            try say.run()
            say.waitUntilExit()
            let result = try await AppleSpeechStt().transcribe(
                .init(audio: .fileURL(url, fileName: "a.wav", mimeType: "audio/wav"), language: "en"))
            XCTAssertTrue(result.text.lowercased().contains("report tomorrow"), result.text)
        #endif
    }
}
