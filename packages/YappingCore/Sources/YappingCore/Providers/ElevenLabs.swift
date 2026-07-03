import Foundation

public let elevenLabsModels: [ModelOption] = [
    .init(id: "scribe_v2", name: "Scribe v2", description: "Latest speech recognition model"),
    .init(id: "scribe_v1", name: "Scribe v1", description: "Previous generation"),
]

/// POST https://api.elevenlabs.io/v1/speech-to-text (multipart).
public struct ElevenLabsStt: SttProvider {
    public let id = "elevenlabs"
    public let displayName = "ElevenLabs"
    public let apiKey: String?
    public let defaultModel: String

    public init(apiKey: String?, defaultModel: String = "scribe_v2") {
        self.apiKey = apiKey
        self.defaultModel = defaultModel
    }

    public var isConfigured: Bool { !(apiKey ?? "").isEmpty }

    public func transcribe(_ request: TranscriptionRequest) async throws -> TranscriptionResult {
        guard isConfigured, let apiKey else {
            throw TranscriptionError.missingAPIKey(provider: displayName)
        }

        let model = request.model ?? defaultModel
        var form = MultipartForm()
        form.addFile(
            "file",
            fileName: request.audio.fileName,
            mimeType: request.audio.mimeType,
            data: try request.audio.bytes())
        form.addField("model_id", value: model)
        if request.language != "auto" {
            form.addField("language_code", value: request.language)
        }

        var urlRequest = URLRequest(
            url: URL(string: "https://api.elevenlabs.io/v1/speech-to-text")!)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        urlRequest.setValue(form.contentType, forHTTPHeaderField: "Content-Type")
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
