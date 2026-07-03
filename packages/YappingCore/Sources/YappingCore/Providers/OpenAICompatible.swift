import Foundation

public struct OpenAICompatibleConfig: Sendable {
    /// e.g. https://api.groq.com/openai/v1 or http://127.0.0.1:8080/v1
    public var baseURL: String
    /// Optional for localhost servers.
    public var apiKey: String?
    public var defaultModel: String
    public var displayName: String
    /// Localhost servers don't need a key; cloud presets do.
    public var requiresAPIKey: Bool

    public init(
        baseURL: String,
        apiKey: String? = nil,
        defaultModel: String,
        displayName: String = "OpenAI-compatible",
        requiresAPIKey: Bool = true
    ) {
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.defaultModel = defaultModel
        self.displayName = displayName
        self.requiresAPIKey = requiresAPIKey
    }

    public static func groq(apiKey: String?) -> Self {
        .init(
            baseURL: "https://api.groq.com/openai/v1",
            apiKey: apiKey,
            defaultModel: "whisper-large-v3",
            displayName: "Groq (Whisper)")
    }

    public static func openAI(apiKey: String?) -> Self {
        .init(
            baseURL: "https://api.openai.com/v1",
            apiKey: apiKey,
            defaultModel: "gpt-4o-mini-transcribe",
            displayName: "OpenAI")
    }

    public static func localServer(baseURL: String = "http://127.0.0.1:8080/v1") -> Self {
        .init(
            baseURL: baseURL,
            defaultModel: "whisper-1",
            displayName: "Local server (whisper.cpp / faster-whisper)",
            requiresAPIKey: false)
    }
}

/// POST {baseURL}/audio/transcriptions — covers OpenAI, Groq, and any local
/// OpenAI-compatible whisper server with a single client.
public struct OpenAICompatibleStt: SttProvider {
    public let id = "openai-compatible"
    public let config: OpenAICompatibleConfig

    public init(_ config: OpenAICompatibleConfig) {
        self.config = config
    }

    public var displayName: String { config.displayName }

    public var isConfigured: Bool {
        config.requiresAPIKey ? !(config.apiKey ?? "").isEmpty : !config.baseURL.isEmpty
    }

    public func transcribe(_ request: TranscriptionRequest) async throws -> TranscriptionResult {
        guard isConfigured else {
            throw TranscriptionError.missingAPIKey(provider: displayName)
        }

        let model = request.model ?? config.defaultModel
        var form = MultipartForm()
        form.addFile(
            "file",
            fileName: request.audio.fileName,
            mimeType: request.audio.mimeType,
            data: try request.audio.bytes())
        form.addField("model", value: model)
        if request.language != "auto" {
            form.addField("language", value: request.language)
        }
        if let prompt = request.prompt {
            form.addField("prompt", value: prompt)
        }
        form.addField("response_format", value: "json")

        let base = config.baseURL.hasSuffix("/") ? String(config.baseURL.dropLast()) : config.baseURL
        guard let url = URL(string: "\(base)/audio/transcriptions") else {
            throw TranscriptionError.invalidResponse("Invalid base URL: \(config.baseURL)")
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue(form.contentType, forHTTPHeaderField: "Content-Type")
        if let apiKey = config.apiKey, !apiKey.isEmpty {
            urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        urlRequest.httpBody = form.finalized()

        let started = Date()
        let json = try await HTTP.requestJSON(urlRequest, providerID: id)
        return TranscriptionResult(
            text: try HTTP.requireText(json["text"], providerID: id),
            providerID: id,
            model: model,
            elapsedMs: Int(Date().timeIntervalSince(started) * 1000))
    }
}
