import AVFoundation
import Foundation

/// Splits long recordings into pieces of at most `maxSeconds`, cutting at the
/// quietest moment of each piece's last few seconds so words stay whole.
public enum AudioSplitter {
    public static func split(
        _ url: URL, maxSeconds: Double = 50, searchSeconds: Double = 8
    ) throws -> [URL] {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let rate = format.sampleRate
        guard Double(file.length) / rate > maxSeconds else { return [url] }

        let window = max(1, Int(rate * 0.05))
        var pieces: [URL] = []
        do {
            while file.framePosition < file.length {
                let start = file.framePosition
                let capacity = AVAudioFrameCount(
                    min(Double(file.length - start), maxSeconds * rate))
                guard capacity > 0,
                    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity)
                else { break }
                try file.read(into: buffer, frameCount: capacity)
                guard buffer.frameLength > 0 else { break }

                if start + AVAudioFramePosition(buffer.frameLength) < file.length,
                    let samples = buffer.floatChannelData?[0]
                {
                    let total = Int(buffer.frameLength)
                    var best = (energy: Float.infinity, frame: total)
                    var frame = max(window, total - Int(searchSeconds * rate))
                    while frame + window <= total {
                        var energy: Float = 0
                        for i in frame ..< frame + window { energy += abs(samples[i]) }
                        if energy < best.energy { best = (energy, frame + window / 2) }
                        frame += window
                    }
                    buffer.frameLength = AVAudioFrameCount(best.frame)
                    file.framePosition = start + AVAudioFramePosition(best.frame)
                }

                let piece = FileManager.default.temporaryDirectory
                    .appendingPathComponent("yapping-part-\(UUID().uuidString).wav")
                pieces.append(piece)
                let output = try AVAudioFile(
                    forWriting: piece, settings: file.fileFormat.settings,
                    commonFormat: format.commonFormat, interleaved: format.isInterleaved)
                try output.write(from: buffer)
            }
        } catch {
            pieces.forEach { try? FileManager.default.removeItem(at: $0) }
            throw error
        }
        return pieces
    }
}
