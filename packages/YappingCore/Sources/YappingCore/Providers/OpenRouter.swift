import Foundation

public struct OpenRouterConfig: Sendable {
    public var apiKey: String?
    /// Audio-capable chat model for STT.
    public var defaultSttModel: String
    /// Text model for cleanup/summaries.
    public var defaultLlmModel: String
    /// Optional attribution headers (OpenRouter ranks apps by these).
    public var appURL: String?
    public var appTitle: String?
    /// Point at another OpenAI-compatible chat endpoint (e.g. Ollama) for LLM calls.
    public var baseURL: String

    public init(
        apiKey: String? = nil,
        defaultSttModel: String = "google/gemini-2.5-flash",
        defaultLlmModel: String = "google/gemini-2.5-flash",
        appURL: String? = nil,
        appTitle: String? = nil,
        baseURL: String = "https://openrouter.ai/api/v1"
    ) {
        self.apiKey = apiKey
        self.defaultSttModel = defaultSttModel
        self.defaultLlmModel = defaultLlmModel
        self.appURL = appURL
        self.appTitle = appTitle
        self.baseURL = baseURL
    }
}

private let transcribeInstruction =
    "Transcribe this audio verbatim in its original language. "
    + "Return ONLY the transcription text with sensible punctuation — "
    + "no preamble, no quotes, no commentary."

/// OpenRouter has no /audio/transcriptions endpoint. STT goes through
/// audio-capable chat models via `input_audio` content parts (wav/mp3 base64).
/// The same client doubles as the LLM backend for cleanup and summaries.
public struct OpenRouterClient: SttProvider, CleanupLlm, IntentLlm {
    public let id = "openrouter"
    public let displayName = "OpenRouter"
    public let config: OpenRouterConfig

    public init(_ config: OpenRouterConfig) {
        self.config = config
    }

    public var isConfigured: Bool { !(config.apiKey ?? "").isEmpty }

    private func chat(_ body: [String: Any]) async throws -> String {
        let base = config.baseURL.hasSuffix("/") ? String(config.baseURL.dropLast()) : config.baseURL
        guard let url = URL(string: "\(base)/chat/completions") else {
            throw TranscriptionError.invalidResponse("Invalid base URL: \(config.baseURL)")
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let apiKey = config.apiKey, !apiKey.isEmpty {
            urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        if let appURL = config.appURL {
            urlRequest.setValue(appURL, forHTTPHeaderField: "HTTP-Referer")
        }
        if let appTitle = config.appTitle {
            urlRequest.setValue(appTitle, forHTTPHeaderField: "X-Title")
        }
        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)

        let json = try await HTTP.requestJSON(urlRequest, providerID: id)
        let choices = json["choices"] as? [[String: Any]]
        let message = choices?.first?["message"] as? [String: Any]
        return try HTTP.requireText(message?["content"], providerID: id)
    }

    public func transcribe(_ request: TranscriptionRequest) async throws -> TranscriptionResult {
        guard isConfigured else {
            throw TranscriptionError.missingAPIKey(provider: displayName)
        }

        let model = request.model ?? config.defaultSttModel
        let base64Audio = try request.audio.bytes().base64EncodedString()
        let languageHint = request.language != "auto"
            ? " The audio language is \"\(request.language)\"." : ""

        let started = Date()
        let text = try await chat([
            "model": model,
            "temperature": 0,
            "messages": [
                [
                    "role": "user",
                    "content": [
                        ["type": "text", "text": transcribeInstruction + languageHint],
                        [
                            "type": "input_audio",
                            "input_audio": [
                                "data": base64Audio,
                                "format": openRouterAudioFormat(request.audio.mimeType),
                            ],
                        ],
                    ],
                ]
            ],
        ])

        return TranscriptionResult(
            text: text,
            providerID: id,
            model: model,
            elapsedMs: Int(Date().timeIntervalSince(started) * 1000))
    }

    /// Generic system+user chat call (capture engine, custom prompts). Unlike
    /// `transcribe`, this works keyless so local Ollama endpoints just work.
    public func complete(
        system: String, user: String, model: String? = nil, temperature: Double = 0
    ) async throws -> String {
        try await chat([
            "model": model ?? config.defaultLlmModel,
            "temperature": temperature,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user],
            ],
        ])
    }

    /// IntentLlm conformance (protocol has no default arguments).
    public func complete(system: String, user: String, model: String?) async throws -> String {
        try await complete(system: system, user: user, model: model, temperature: 0)
    }

    /// Grammar/punctuation polish. Uses spec/prompts/cleanup.md.
    public func cleanup(_ text: String, model: String?) async throws -> String {
        try await complete(
            system: Prompts.cleanupSystem, user: text, model: model, temperature: 0.2)
    }

    /// Translate to a target language. Uses spec/prompts/translate.md.
    public func translate(
        _ text: String, to targetLanguage: String, model: String? = nil
    ) async throws -> String {
        let system = Prompts.translateSystem.replacingOccurrences(
            of: "{{TARGET}}", with: targetLanguage)
        return try await complete(system: system, user: text, model: model, temperature: 0.2)
    }

    /// Structured notes from a long transcript. Uses spec/prompts/summary.md.
    public func summarize(_ transcript: String, model: String? = nil) async throws -> String {
        try await complete(
            system: Prompts.summarySystem, user: transcript, model: model, temperature: 0.3)
    }
}
