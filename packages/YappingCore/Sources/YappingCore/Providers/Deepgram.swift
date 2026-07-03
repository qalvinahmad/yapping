import Foundation

public let deepgramModels: [ModelOption] = [
    .init(id: "nova-3", name: "Nova-3", description: "Best general ASR, noisy/multi-speaker audio"),
    .init(id: "nova-2", name: "Nova-2", description: "Wider language coverage, filler words"),
    .init(id: "flux", name: "Flux", description: "Streaming model, English only"),
]

/// POST https://api.deepgram.com/v1/listen with the raw audio bytes as body.
public struct DeepgramStt: SttProvider {
    public let id = "deepgram"
    public let displayName = "Deepgram"
    public let apiKey: String?
    public let defaultModel: String

    public init(apiKey: String?, defaultModel: String = "nova-3") {
        self.apiKey = apiKey
        self.defaultModel = defaultModel
    }

    public var isConfigured: Bool { !(apiKey ?? "").isEmpty }

    /// UI id → API id mapping (from the spec).
    private func apiModelID(_ modelID: String) -> String {
        modelID == "flux" ? "flux-general-en" : modelID
    }

    public func transcribe(_ request: TranscriptionRequest) async throws -> TranscriptionResult {
        guard isConfigured, let apiKey else {
            throw TranscriptionError.missingAPIKey(provider: displayName)
        }

        let model = request.model ?? defaultModel
        var components = URLComponents(string: "https://api.deepgram.com/v1/listen")!
        var query = [
            URLQueryItem(name: "model", value: apiModelID(model)),
            URLQueryItem(name: "smart_format", value: "true"),
        ]
        if request.language != "auto" {
            query.append(URLQueryItem(name: "language", value: request.language))
        }
        components.queryItems = query

        var urlRequest = URLRequest(url: components.url!)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("Token \(apiKey)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue(request.audio.mimeType, forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = try request.audio.bytes()

        let started = Date()
        let json = try await HTTP.requestJSON(urlRequest, providerID: id)
        let results = json["results"] as? [String: Any]
        let channels = results?["channels"] as? [[String: Any]]
        let alternatives = channels?.first?["alternatives"] as? [[String: Any]]
        let transcript = alternatives?.first?["transcript"]

        return TranscriptionResult(
            text: try HTTP.requireText(transcript, providerID: id),
            providerID: id,
            model: model,
            elapsedMs: Int(Date().timeIntervalSince(started) * 1000))
    }
}
