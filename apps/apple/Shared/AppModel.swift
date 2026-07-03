import Foundation
import SwiftUI
import YappingCore

#if os(macOS)
    import AppKit
#else
    import UIKit
#endif

enum Phase {
    case idle, recording, processing
}

@MainActor
final class AppModel: ObservableObject {
    @Published var settings: AppSettings
    @Published var phase: Phase = .idle
    @Published var status = ""
    @Published var errorMessage: String?
    @Published var result = ""
    @Published var history: [HistoryEntry]

    private let store = SettingsStore()
    private let recorder = AudioRecorderService()

    init() {
        let store = SettingsStore()
        settings = store.readSettings()
        history = store.readHistory()
    }

    var missingKey: Bool {
        switch settings.provider {
        case .groq: return settings.groqApiKey.isEmpty
        case .openai: return settings.openaiApiKey.isEmpty
        case .deepgram: return settings.deepgramApiKey.isEmpty
        case .elevenlabs: return settings.elevenlabsApiKey.isEmpty
        case .openrouter: return settings.openrouterApiKey.isEmpty
        case .localServer: return false
        }
    }

    func saveSettings(_ updated: AppSettings) {
        settings = updated
        store.writeSettings(updated)
    }

    func clearHistory() {
        history = []
        store.clearHistory()
    }

    private func buildProvider() -> any SttProvider {
        switch settings.provider {
        case .groq:
            return OpenAICompatibleStt(.groq(apiKey: settings.groqApiKey))
        case .openai:
            return OpenAICompatibleStt(.openAI(apiKey: settings.openaiApiKey))
        case .localServer:
            return OpenAICompatibleStt(.localServer(baseURL: settings.localServerURL))
        case .deepgram:
            return DeepgramStt(apiKey: settings.deepgramApiKey)
        case .elevenlabs:
            return ElevenLabsStt(apiKey: settings.elevenlabsApiKey)
        case .openrouter:
            return OpenRouterClient(
                .init(apiKey: settings.openrouterApiKey, appTitle: "Yapping"))
        }
    }

    func toggleRecording() {
        switch phase {
        case .idle:
            Task { await start() }
        case .recording:
            Task { await stopAndTranscribe() }
        case .processing:
            break
        }
    }

    func cancelRecording() {
        recorder.cancel()
        phase = .idle
        status = ""
    }

    private func start() async {
        errorMessage = nil
        result = ""
        guard await recorder.requestPermission() else {
            errorMessage = "Microphone permission denied"
            return
        }
        do {
            _ = try recorder.start()
            phase = .recording
            status = "Listening…"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func stopAndTranscribe() async {
        guard let url = recorder.stop() else {
            phase = .idle
            return
        }
        phase = .processing
        status = "Transcribing…"
        defer { try? FileManager.default.removeItem(at: url) }

        do {
            let transcription = try await transcribeWithFallback(
                TranscriptionRequest(
                    audio: .fileURL(url, fileName: "dictation.wav", mimeType: "audio/wav"),
                    language: settings.language),
                primary: buildProvider())

            let llm: OpenRouterClient? =
                settings.llmCleanup && !settings.openrouterApiKey.isEmpty
                ? OpenRouterClient(
                    .init(apiKey: settings.openrouterApiKey, appTitle: "Yapping"))
                : nil
            if llm != nil { status = "Polishing with LLM…" }
            let text = try await postProcess(transcription.text, llm: llm)

            let entry = HistoryEntry(
                id: UUID().uuidString,
                text: text,
                providerID: transcription.providerID,
                model: transcription.model,
                createdAt: Date())
            history.insert(entry, at: 0)
            store.writeHistory(history)

            copyToClipboard(text)
            result = text
            status = "Copied to clipboard"
        } catch {
            errorMessage = error.localizedDescription
            status = ""
        }
        phase = .idle
    }

    func copyToClipboard(_ text: String) {
        #if os(macOS)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        #else
            UIPasteboard.general.string = text
        #endif
    }
}
