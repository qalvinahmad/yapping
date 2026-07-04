import Foundation
import YappingCore

/// Target languages for Instant Translation. No "auto" — a translation needs
/// a specific target. Raw values are human-readable names, substituted
/// directly into the translate prompt.
enum TranslateLanguage: String, CaseIterable, Identifiable {
    case english = "English"
    case indonesian = "Indonesian"
    case japanese = "Japanese"
    case korean = "Korean"
    case chinese = "Chinese"
    case spanish = "Spanish"
    case french = "French"
    case german = "German"

    var id: String { rawValue }
}

enum ProviderChoice: String, CaseIterable, Identifiable {
    case groq
    case openai
    case localServer
    case deepgram
    case elevenlabs
    case openrouter

    var id: String { rawValue }

    var label: String {
        switch self {
        case .groq: return "Groq (Whisper)"
        case .openai: return "OpenAI"
        case .localServer: return "Local server (whisper.cpp)"
        case .deepgram: return "Deepgram"
        case .elevenlabs: return "ElevenLabs"
        case .openrouter: return "OpenRouter (audio chat model)"
        }
    }
}

struct AppSettings {
    var provider: ProviderChoice = .localServer
    var language = "auto"
    var groqApiKey = ""
    var openaiApiKey = ""
    var deepgramApiKey = ""
    var elevenlabsApiKey = ""
    var openrouterApiKey = ""
    var localServerURL = "http://127.0.0.1:8080/v1"
    var llmCleanup = false
    /// Capture Engine: extract tasks/ideas/notes into the AI Inbox.
    var captureEnabled = false
    /// Optional OpenAI-compatible chat endpoint for LLM steps (e.g. Ollama).
    /// Empty = OpenRouter.
    var llmBaseURL = ""
    /// Memory Engine: embed captured items and auto-link related ones.
    var memoryEnabled = false
    /// Instant Translation: translate the cleaned result into [translateTargetLanguage].
    var translateEnabled = false
    var translateTargetLanguage: TranslateLanguage = .english
    /// Voice Commands: interpret phrases starting with tambah/cari/ringkas
    /// (or add/search/summarize) as commands instead of dictation. Opt-in —
    /// see spec/commands-contract.md for why this defaults to off.
    var commandsEnabled = false
}

/// Non-secret settings + history in UserDefaults; keys in the Keychain.
struct SettingsStore {
    private let defaults = UserDefaults.standard
    private let keychain = KeychainStore()

    private static let settingsKey = "yapping.settings.v1"
    private static let historyKey = "yapping.history.v1"

    func readSettings() -> AppSettings {
        var settings = AppSettings()
        if let json = defaults.dictionary(forKey: Self.settingsKey) {
            if let raw = json["provider"] as? String,
                let provider = ProviderChoice(rawValue: raw)
            {
                settings.provider = provider
            }
            settings.language = json["language"] as? String ?? "auto"
            settings.localServerURL =
                json["localServerUrl"] as? String ?? "http://127.0.0.1:8080/v1"
            settings.llmCleanup = json["llmCleanup"] as? Bool ?? false
            settings.captureEnabled = json["captureEnabled"] as? Bool ?? false
            settings.llmBaseURL = json["llmBaseUrl"] as? String ?? ""
            settings.memoryEnabled = json["memoryEnabled"] as? Bool ?? false
            settings.translateEnabled = json["translateEnabled"] as? Bool ?? false
            if let raw = json["translateTargetLanguage"] as? String,
                let lang = TranslateLanguage(rawValue: raw)
            {
                settings.translateTargetLanguage = lang
            }
            settings.commandsEnabled = json["commandsEnabled"] as? Bool ?? false
        }
        settings.groqApiKey = keychain.read(KeychainStore.groq)
        settings.openaiApiKey = keychain.read(KeychainStore.openai)
        settings.deepgramApiKey = keychain.read(KeychainStore.deepgram)
        settings.elevenlabsApiKey = keychain.read(KeychainStore.elevenlabs)
        settings.openrouterApiKey = keychain.read(KeychainStore.openrouter)
        return settings
    }

    func writeSettings(_ settings: AppSettings) {
        keychain.write(KeychainStore.groq, value: settings.groqApiKey)
        keychain.write(KeychainStore.openai, value: settings.openaiApiKey)
        keychain.write(KeychainStore.deepgram, value: settings.deepgramApiKey)
        keychain.write(KeychainStore.elevenlabs, value: settings.elevenlabsApiKey)
        keychain.write(KeychainStore.openrouter, value: settings.openrouterApiKey)
        defaults.set(
            [
                "provider": settings.provider.rawValue,
                "language": settings.language,
                "localServerUrl": settings.localServerURL,
                "llmCleanup": settings.llmCleanup,
                "captureEnabled": settings.captureEnabled,
                "llmBaseUrl": settings.llmBaseURL,
                "memoryEnabled": settings.memoryEnabled,
                "translateEnabled": settings.translateEnabled,
                "translateTargetLanguage": settings.translateTargetLanguage.rawValue,
                "commandsEnabled": settings.commandsEnabled,
            ] as [String: Any],
            forKey: Self.settingsKey)
    }

    func readHistory() -> [HistoryEntry] {
        guard let data = defaults.data(forKey: Self.historyKey),
            let history = try? JSONDecoder().decode([HistoryEntry].self, from: data)
        else { return [] }
        return history
    }

    func writeHistory(_ history: [HistoryEntry]) {
        guard let data = try? JSONEncoder().encode(Array(history.prefix(100))) else { return }
        defaults.set(data, forKey: Self.historyKey)
    }

    func clearHistory() {
        defaults.removeObject(forKey: Self.historyKey)
    }
}
