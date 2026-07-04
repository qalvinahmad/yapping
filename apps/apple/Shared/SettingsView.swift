import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State var settings: AppSettings
    let onSave: (AppSettings) -> Void

    private static let languages: [(String, String)] = [
        ("auto", "Auto-detect"),
        ("id", "Indonesian"),
        ("en", "English"),
        ("ja", "Japanese"),
        ("ko", "Korean"),
        ("zh", "Chinese"),
        ("es", "Spanish"),
        ("fr", "French"),
        ("de", "German"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Form {
                Picker("Provider", selection: $settings.provider) {
                    ForEach(ProviderChoice.allCases) { provider in
                        Text(provider.label).tag(provider)
                    }
                }
                Picker("Language", selection: $settings.language) {
                    ForEach(Self.languages, id: \.0) { code, label in
                        Text(label).tag(code)
                    }
                }

                switch settings.provider {
                case .groq:
                    SecureField("Groq API key (gsk_…)", text: $settings.groqApiKey)
                case .openai:
                    SecureField("OpenAI API key (sk-…)", text: $settings.openaiApiKey)
                case .deepgram:
                    SecureField("Deepgram API key", text: $settings.deepgramApiKey)
                case .elevenlabs:
                    SecureField("ElevenLabs API key", text: $settings.elevenlabsApiKey)
                case .localServer:
                    TextField("Server URL", text: $settings.localServerURL)
                case .openrouter:
                    EmptyView()
                }
                if settings.provider == .openrouter || settings.llmCleanup
                    || settings.captureEnabled || settings.translateEnabled
                {
                    SecureField("OpenRouter API key (sk-or-…)", text: $settings.openrouterApiKey)
                }

                Toggle("LLM cleanup after transcription", isOn: $settings.llmCleanup)
                Toggle("AI Capture — tasks & ideas → Inbox", isOn: $settings.captureEnabled)

                if settings.llmCleanup || settings.captureEnabled || settings.translateEnabled {
                    TextField(
                        "LLM endpoint (optional, e.g. Ollama; empty = OpenRouter)",
                        text: $settings.llmBaseURL)
                }

                Toggle(
                    "Instant Translation — show the result translated into another language",
                    isOn: $settings.translateEnabled)

                if settings.translateEnabled {
                    Picker("Translate to", selection: $settings.translateTargetLanguage) {
                        ForEach(TranslateLanguage.allCases) { lang in
                            Text(lang.rawValue).tag(lang)
                        }
                    }
                }

                Toggle(
                    "Memory Engine — embed captured items and auto-link related ones",
                    isOn: $settings.memoryEnabled)

                if settings.memoryEnabled && settings.llmBaseURL.isEmpty
                    && settings.provider != .openai
                {
                    SecureField(
                        "OpenAI API key (embeddings fallback)",
                        text: $settings.openaiApiKey)
                }

                Toggle(
                    "Voice Commands — \"tambah tugas…\", \"cari…\", \"ringkas\" instead of dictation",
                    isOn: $settings.commandsEnabled)

                Text(
                    "Keys are stored in the Keychain and sent only to the provider you pick."
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            #if os(macOS)
                .formStyle(.grouped)
            #endif

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") {
                    onSave(settings)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding()
        }
        #if os(macOS)
            .frame(width: 420, height: 420)
        #endif
    }
}
