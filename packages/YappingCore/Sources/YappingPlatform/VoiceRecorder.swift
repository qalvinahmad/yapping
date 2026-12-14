import AVFoundation
import Foundation

/// Records WAV 16 kHz mono — what whisper servers expect, and the only
/// container (besides mp3) that OpenRouter input_audio accepts.
public final class VoiceRecorder {
    public struct Recording: Sendable {
        public let url: URL
        public let seconds: Double
        /// Loudest level heard, 0–1. Near zero means nobody spoke: skip the
        /// transcription, whisper models invent text for silence.
        public let peak: Double

        public var isSilent: Bool { peak < 0.08 }

        public init(url: URL, seconds: Double, peak: Double) {
            self.url = url
            self.seconds = seconds
            self.peak = peak
        }
    }

    public enum Failure: LocalizedError {
        case cannotRecord

        public var errorDescription: String? { "The microphone could not start recording" }
    }

    private var recorder: AVAudioRecorder?
    private var peak = 0.0

    public init() {}

    public func requestPermission() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    public func start() throws {
        cancel()
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("yapping-\(UUID().uuidString).wav")

        #if os(iOS)
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .default)
            try session.setActive(true)
        #endif

        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
        ]
        let recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder.isMeteringEnabled = true
        guard recorder.record() else { throw Failure.cannotRecord }
        peak = 0
        self.recorder = recorder
    }

    public var isRecording: Bool { recorder?.isRecording ?? false }
    public var seconds: Double { recorder?.currentTime ?? 0 }

    /// Current loudness, 0–1, for a live waveform. Poll it while recording.
    public func level() -> Double {
        guard let recorder else { return 0 }
        recorder.updateMeters()
        let value = Self.normalized(decibels: Double(recorder.averagePower(forChannel: 0)))
        peak = max(peak, value)
        return value
    }

    static func normalized(decibels: Double) -> Double {
        min(1, max(0, (decibels + 50) / 45))
    }

    /// Stop and return the recording, or nil when nothing was recording.
    @discardableResult
    public func stop() -> Recording? {
        guard let recorder else { return nil }
        _ = level()
        let recording = Recording(url: recorder.url, seconds: recorder.currentTime, peak: peak)
        recorder.stop()
        self.recorder = nil
        #if os(iOS)
            try? AVAudioSession.sharedInstance().setActive(false)
        #endif
        return recording
    }

    public func cancel() {
        if let recording = stop() {
            try? FileManager.default.removeItem(at: recording.url)
        }
    }
}
