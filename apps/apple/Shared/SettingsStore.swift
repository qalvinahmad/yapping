import Foundation
import YappingCore

#if os(macOS)
    import AppKit
#endif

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
    case apple
    case groq
    case openai
    case localServer
    case deepgram
    case elevenlabs
    case openrouter

    var id: String { rawValue }

    var label: String {
        switch self {
        case .apple: return "Apple Speech (no key)"
        case .groq: return "Groq (Whisper)"
        case .openai: return "OpenAI"
        case .localServer: return "Local server (whisper.cpp)"
        case .deepgram: return "Deepgram"
        case .elevenlabs: return "ElevenLabs"
        case .openrouter: return "OpenRouter (audio chat model)"
        }
    }
}

#if os(macOS)
    /// Global dictation shortcut. macOS does not report when another app uses
    /// the same one (both then react), so the user must be able to change it.
    enum DictationShortcut: String, CaseIterable, Identifiable {
        case optionSpace, controlOptionSpace, shiftOptionSpace

        var id: String { rawValue }

        var modifiers: NSEvent.ModifierFlags {
            switch self {
            case .optionSpace: return .option
            case .controlOptionSpace: return [.control, .option]
            case .shiftOptionSpace: return [.shift, .option]
            }
        }

        var label: String {
            switch self {
            case .optionSpace: return "⌥Space"
            case .controlOptionSpace: return "⌃⌥Space"
            case .shiftOptionSpace: return "⇧⌥Space"
            }
        }
    }
#endif

struct AppSettings {
    var provider: ProviderChoice = .apple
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
    /// Personal dictionary, applied after filler removal.
    var dictionary: [DictionaryRule] = []
    /// macOS: type the result into the focused app after a hotkey dictation.
    var autoPaste = true
    #if os(macOS)
        /// Floating status pill while dictating.
        var showPill = true
        var shortcut: DictationShortcut = .optionSpace
    #endif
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
            settings.autoPaste = json["autoPaste"] as? Bool ?? true
            #if os(macOS)
                settings.showPill = json["showPill"] as? Bool ?? true
                settings.shortcut =
                    (json["shortcut"] as? String).flatMap(DictationShortcut.init) ?? .optionSpace
            #endif
            settings.dictionary = (json["dictionary"] as? [[String]] ?? [])
                .filter { $0.count == 2 }
                .map { DictionaryRule(from: $0[0], to: $0[1]) }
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
        var json: [String: Any] = [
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
            "autoPaste": settings.autoPaste,
            "dictionary": settings.dictionary.map { [$0.from, $0.to] },
        ]
        #if os(macOS)
            json["showPill"] = settings.showPill
            json["shortcut"] = settings.shortcut.rawValue
        #endif
        defaults.set(json, forKey: Self.settingsKey)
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
