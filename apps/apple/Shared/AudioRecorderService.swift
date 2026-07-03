import AVFoundation
import Foundation

/// Records WAV 16 kHz mono — what whisper servers expect, and the only
/// container (besides mp3) that OpenRouter input_audio accepts.
final class AudioRecorderService {
    private var recorder: AVAudioRecorder?

    func requestPermission() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    func start() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("yapping-\(Int(Date().timeIntervalSince1970 * 1000)).wav")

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
        recorder.record()
        self.recorder = recorder
        return url
    }

    /// Stop and return the recording URL, or nil when nothing was recording.
    @discardableResult
    func stop() -> URL? {
        defer { recorder = nil }
        guard let recorder else { return nil }
        let url = recorder.url
        recorder.stop()
        #if os(iOS)
            try? AVAudioSession.sharedInstance().setActive(false)
        #endif
        return url
    }

    func cancel() {
        if let url = stop() {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
