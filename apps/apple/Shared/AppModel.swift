import Foundation
import SwiftUI
import YappingCore
import YappingPlatform

#if os(macOS)
    import AppKit
#else
    import UIKit
#endif

enum Phase {
    case idle, recording, processing
}

/// What the floating status pill shows (macOS).
enum PillState: Equatable {
    case hidden, recording, processing
    case done(String)
    case failed(String)
}

@MainActor
final class AppModel: ObservableObject {
    @Published var settings: AppSettings
    @Published var phase: Phase = .idle
    @Published var status = ""
    @Published var errorMessage: String?
    @Published var result = ""
    @Published var translatedResult: String?
    @Published var history: [HistoryEntry]
    @Published var inbox: [InboxEntry]
    @Published var related: [String: [RelatedDisplay]] = [:]
    @Published var searchQuery: String?
    @Published var summaryText: String?
    /// True once mic access has been denied — Apple platforms never
    /// re-prompt after that, so the only way forward is System Settings.
    @Published var permissionBlocked = false
    @Published private(set) var pill: PillState = .hidden
    /// Recent loudness values (0–1) for the pill's live waveform.
    @Published private(set) var levels = [Double](repeating: 0, count: 24)
    @Published private(set) var elapsed = 0.0

    private let store = SettingsStore()
    private let memoryStore = MemoryStore()
    private let recorder: any Microphone
    private let actionEngine = ActionEngine()
    #if os(macOS)
        private let hotKey = DictationHotKey()
        /// Escape is only claimed while recording, so other apps keep it.
        private let escapeKey = DictationHotKey()
        private var statusPill: StatusPillController?
        private var pillReset: Task<Void, Never>?
        private var pressedAt = Date.distantPast
        /// Set while the running dictation was started by the hotkey: its
        /// result belongs in the app the user is typing in.
        private var pasteWhenDone = false
    #endif

    init() {
        recorder = Self.makeMicrophone()
        let store = SettingsStore()
        settings = store.readSettings()
        history = store.readHistory()
        let memoryStore = MemoryStore()
        inbox = memoryStore.readAll()
        related = Self.computeRelated(memoryStore, inbox)
        #if os(macOS)
            hotKey.onPress = { [weak self] in self?.hotKeyPressed() }
            hotKey.onRelease = { [weak self] in self?.hotKeyReleased() }
            escapeKey.onPress = { [weak self] in self?.cancelRecording() }
            registerHotKey()
            statusPill = StatusPillController(model: self)
        #endif
    }

    private static func makeMicrophone() -> any Microphone {
        #if DEBUG
            if let path = ProcessInfo.processInfo.environment["YAPPING_AUDIO_FILE"] {
                return FileMicrophone(source: URL(fileURLWithPath: path))
            }
        #endif
        return VoiceRecorder()
    }

    #if os(macOS)
        private func registerHotKey() {
            if !hotKey.register(keyCode: 49, modifiers: settings.shortcut.modifiers) {
                errorMessage = "\(settings.shortcut.label) is taken — pick another in Settings."
            }
        }

        /// Show the outcome in the pill for a moment, then hide it.
        private func flashPill(_ state: PillState, seconds: Double) {
            pill = state
            pillReset?.cancel()
            pillReset = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                if !Task.isCancelled { self?.pill = .hidden }
            }
        }

        /// Tap toggles; hold records until release.
        private func hotKeyPressed() {
            switch phase {
            case .idle:
                pressedAt = Date()
                // Nothing to type into when Yapping itself is in front.
                pasteWhenDone = settings.autoPaste && !NSApp.isActive
                if pasteWhenDone, !TextInserter.isAllowed { TextInserter.requestPermission() }
                Task { await start() }
            case .recording:
                pressedAt = .distantPast
                Task { await stopAndTranscribe() }
            case .processing:
                break
            }
        }

        private func hotKeyReleased() {
            guard pressedAt != .distantPast else { return }
            let held = Date().timeIntervalSince(pressedAt) > 0.5
            if held, phase == .recording { Task { await stopAndTranscribe() } }
        }
    #endif

    private static func computeRelated(
        _ store: MemoryStore, _ items: [InboxEntry]
    ) -> [String: [RelatedDisplay]] {
        Dictionary(uniqueKeysWithValues: items.map { ($0.id, store.relatedTitles($0.id)) })
    }

    var missingKey: Bool {
        switch settings.provider {
        case .apple: return false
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
        #if os(macOS)
            registerHotKey()
        #endif
    }

    func clearHistory() {
        history = []
        store.clearHistory()
    }

    func toggleInboxDone(_ id: String) {
        guard let index = inbox.firstIndex(where: { $0.id == id }) else { return }
        inbox[index].done.toggle()
        memoryStore.upsert(inbox[index])
    }

    func deleteInboxEntry(_ id: String) {
        inbox.removeAll { $0.id == id }
        related.removeValue(forKey: id)
        memoryStore.delete(id)
    }

    func clearInbox() {
        inbox = []
        related = [:]
        memoryStore.clear()
    }

    /// Native Action Engine entry point: reminder/calendar/email for a given
    /// inbox item. `planAction` (core) resolves the spoken due date; the
    /// EventKit calls create real Reminders/Calendar entries.
    func performAction(for entry: InboxEntry) async {
        guard let planned = planAction(entry.item, Date()) else { return }
        do {
            switch planned.type {
            case .reminder:
                try await actionEngine.addReminder(
                    title: planned.title, due: planned.start, notes: entry.item.details)
                status = "Reminder added"
            case .calendar:
                try await actionEngine.addCalendarEvent(
                    title: planned.title, start: planned.start, hasTime: planned.hasTime,
                    notes: entry.item.details)
                status = "Added to Calendar"
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func emailItem(_ entry: InboxEntry) {
        actionEngine.openMailto(subject: entry.item.title, body: entry.item.details ?? "")
    }

    /// Items to render in the Inbox: all of them, or a search filter's matches.
    var visibleInbox: [InboxEntry] {
        guard let query = searchQuery, !query.isEmpty else { return inbox }
        let lower = query.lowercased()
        return inbox.filter { entry in
            entry.item.title.lowercased().contains(lower)
                || (entry.item.details?.lowercased().contains(lower) ?? false)
        }
    }

    /// Executes a matched Voice Command; returns the status text to show.
    private func runVoiceCommand(_ command: VoiceCommand) async -> String {
        switch command {
        case .addTask(let title):
            let item = CapturedItem(kind: .task, title: title)
            let saved = await addCapturedItems(memoryStore, [item], settings)
            inbox = saved + inbox
            related = Self.computeRelated(memoryStore, inbox)
            return "Task added: \(title)"
        case .search(let query):
            let lower = query.lowercased()
            let count = inbox.filter { entry in
                entry.item.title.lowercased().contains(lower)
                    || (entry.item.details?.lowercased().contains(lower) ?? false)
            }.count
            searchQuery = query
            summaryText = nil
            return "\(count) result(s) for \"\(query)\""
        case .summarize:
            guard let llm = makeLlm() else {
                return "Add an OpenRouter key or LLM endpoint to summarize"
            }
            let recent = history.prefix(5).map(\.text).joined(separator: "\n\n")
            guard !recent.isEmpty else { return "No recent dictations to summarize" }
            do {
                let summary = try await llm.summarize(recent)
                summaryText = summary
                searchQuery = nil
                return "Summary ready"
            } catch {
                return "Summarize failed: \(error.localizedDescription)"
            }
        }
    }

    /// LLM client for cleanup/capture. `llmBaseURL` points at any
    /// OpenAI-compatible chat endpoint (e.g. local Ollama, keyless);
    /// empty means OpenRouter with the user's key.
    private func makeLlm() -> OpenRouterClient? {
        if !settings.llmBaseURL.isEmpty {
            return OpenRouterClient(
                .init(
                    apiKey: settings.openrouterApiKey.isEmpty ? nil : settings.openrouterApiKey,
                    defaultLlmModel: "qwen3:8b",
                    appTitle: "Yapping",
                    baseURL: settings.llmBaseURL))
        }
        if !settings.openrouterApiKey.isEmpty {
            return OpenRouterClient(
                .init(apiKey: settings.openrouterApiKey, appTitle: "Yapping"))
        }
        return nil
    }

    private func buildProvider() -> any SttProvider {
        switch settings.provider {
        case .apple:
            return AppleSpeechStt()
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
        guard phase == .recording else { return }
        recorder.cancel()
        phase = .idle
        status = ""
        #if os(macOS)
            escapeKey.unregister()
            pasteWhenDone = false
            pill = .hidden
        #endif
    }

    private func start() async {
        await beginRecording()
        #if os(macOS)
            if phase == .recording {
                pillReset?.cancel()
                if settings.showPill { pill = .recording }
                escapeKey.register(keyCode: 53, modifiers: [])
            } else {
                pasteWhenDone = false
                showOutcome()
            }
        #endif
    }

    #if os(macOS)
        /// The main window may be closed or hidden, so results and errors
        /// have to be visible in the pill as well.
        private func showOutcome() {
            guard settings.showPill else {
                pill = .hidden
                return
            }
            if let errorMessage {
                flashPill(.failed(errorMessage), seconds: 4)
            } else if !status.isEmpty {
                flashPill(.done(status), seconds: 2)
            } else {
                pill = .hidden
            }
        }
    #endif

    private func beginRecording() async {
        errorMessage = nil
        permissionBlocked = false
        result = ""
        translatedResult = nil
        guard !missingKey else {
            errorMessage = "Add an API key in Settings (\(settings.provider.label))"
            return
        }
        guard await recorder.requestPermission() else {
            errorMessage = "Microphone permission denied — enable it in Settings to record."
            permissionBlocked = true
            return
        }
        do {
            try recorder.start()
            phase = .recording
            status = "Listening…"
            levels = levels.map { _ in 0 }
            elapsed = 0
            Task { [weak self] in
                while let self, self.phase == .recording {
                    self.levels = self.levels.dropFirst() + [self.recorder.level()]
                    self.elapsed = self.recorder.seconds
                    try? await Task.sleep(nanoseconds: 50_000_000)
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func stopAndTranscribe() async {
        #if os(macOS)
            escapeKey.unregister()
            if settings.showPill { pill = .processing }
            defer {
                pasteWhenDone = false
                showOutcome()
            }
        #endif
        guard let recording = recorder.stop() else {
            phase = .idle
            return
        }
        let url = recording.url
        phase = .processing
        status = "Transcribing…"
        defer { try? FileManager.default.removeItem(at: url) }
        guard !recording.isSilent else {
            errorMessage = "No speech heard — check the microphone."
            status = ""
            phase = .idle
            return
        }

        do {
            let transcription = try await transcribeWithFallback(
                TranscriptionRequest(
                    audio: .fileURL(url, fileName: "dictation.wav", mimeType: "audio/wav"),
                    language: settings.language),
                primary: buildProvider(),
                // Apple Speech needs no key, so it can step in for a cloud provider.
                // Never for the local server: its users chose to keep audio here.
                fallback: [.apple, .localServer].contains(settings.provider)
                    ? nil : AppleSpeechStt(),
                timeoutSeconds: max(8, 8 + recording.seconds))

            // Voice Commands: checked on the raw transcript, before any
            // processing — see spec/commands-contract.md for why. A match
            // skips cleanup/capture/translation entirely.
            if settings.commandsEnabled, let command = matchVoiceCommand(transcription.text) {
                status = await runVoiceCommand(command)
                phase = .idle
                return
            }

            let llm = makeLlm()
            if settings.llmCleanup && llm != nil { status = "Polishing with LLM…" }
            let text = try await postProcess(
                transcription.text, dictionary: settings.dictionary, llm: settings.llmCleanup ? llm : nil)

            // Capture Engine: transcript → structured intents for the AI Inbox.
            var captured: [CapturedItem] = []
            if settings.captureEnabled, let llm {
                status = "Extracting tasks & ideas…"
                // Capture is best-effort; the dictation result must never be lost to it.
                captured = (try? await extractIntents(text, llm: llm)) ?? []
            }

            let entry = HistoryEntry(
                id: UUID().uuidString,
                text: text,
                providerID: transcription.providerID,
                model: transcription.model,
                createdAt: Date())
            history.insert(entry, at: 0)
            store.writeHistory(history)

            if !captured.isEmpty {
                if settings.memoryEnabled { status = "Linking related items…" }
                let saved = await addCapturedItems(memoryStore, captured, settings)
                inbox = saved + inbox
                related = Self.computeRelated(memoryStore, inbox)
            }

            // Instant Translation: best-effort — a failed call just omits translatedResult.
            var translated: String?
            if settings.translateEnabled, let llm {
                status = "Translating to \(settings.translateTargetLanguage.rawValue)…"
                translated = try? await llm.translate(
                    text, to: settings.translateTargetLanguage.rawValue)
            }

            // Instant Translation: the translated text is the useful paste target.
            var delivered = "Copied to clipboard"
            #if os(macOS)
                if pasteWhenDone {
                    delivered = TextInserter.insert(translated ?? text, restoreClipboard: false)
                        ? "Typed and copied"
                        : "Copied — allow Accessibility to auto-type"
                } else {
                    copyToClipboard(translated ?? text)
                }
            #else
                copyToClipboard(translated ?? text)
            #endif
            result = text
            translatedResult = translated
            status = captured.isEmpty
                ? delivered
                : "\(delivered) · \(captured.count) to Inbox"
        } catch {
            errorMessage = error.localizedDescription
            status = ""
        }
        phase = .idle
    }

    /// Deep-links to this app's microphone privacy settings — the only way
    /// to recover from a denied mic prompt on Apple platforms.
    func openSystemSettings() {
        #if os(macOS)
            if let url = URL(
                string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
            {
                NSWorkspace.shared.open(url)
            }
        #else
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        #endif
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
