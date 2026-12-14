import AVFoundation
import Foundation
import YappingPlatform

/// What AppModel needs from a recorder.
protocol Microphone: AnyObject {
    var seconds: Double { get }
    func requestPermission() async -> Bool
    func start() throws
    func level() -> Double
    func stop() -> VoiceRecorder.Recording?
    func cancel()
}

extension VoiceRecorder: Microphone {}

#if DEBUG
    /// Plays a WAV file in place of the microphone, in real time, so the whole
    /// dictation flow can be tested without a person speaking:
    /// `YAPPING_AUDIO_FILE=/path/to.wav Yapping-macOS.app/Contents/MacOS/Yapping-macOS`
    final class FileMicrophone: Microphone {
        private let source: URL
        private var samples: [Float] = []
        private var rate = 16000.0
        private var startedAt: Date?
        private var peak = 0.0

        init(source: URL) { self.source = source }

        var seconds: Double { startedAt.map { Date().timeIntervalSince($0) } ?? 0 }

        func requestPermission() async -> Bool { true }

        func start() throws {
            let file = try AVAudioFile(forReading: source)
            guard let buffer = AVAudioPCMBuffer(
                pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
            else { throw VoiceRecorder.Failure.cannotRecord }
            try file.read(into: buffer)
            rate = file.processingFormat.sampleRate
            samples = Array(
                UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
            peak = 0
            startedAt = Date()
        }

        func level() -> Double {
            let start = Int(seconds * rate)
            let slice = samples.dropFirst(start).prefix(Int(rate * 0.05))
            guard !slice.isEmpty else { return 0 }
            let rms = sqrt(slice.reduce(0) { $0 + $1 * $1 } / Float(slice.count))
            let value = min(1, max(0, (20 * log10(Double(max(rms, 1e-7))) + 50) / 45))
            peak = max(peak, value)
            return value
        }

        func stop() -> VoiceRecorder.Recording? {
            guard startedAt != nil else { return nil }
            let copy = FileManager.default.temporaryDirectory
                .appendingPathComponent("yapping-\(UUID().uuidString).wav")
            try? FileManager.default.copyItem(at: source, to: copy)
            defer { startedAt = nil }
            return .init(url: copy, seconds: seconds, peak: peak)
        }

        func cancel() {
            if let recording = stop() { try? FileManager.default.removeItem(at: recording.url) }
        }
    }
#endif
