import Foundation

/// OpenAI-compatible /embeddings client. Works keyless against local Ollama
/// (nomic-embed-text, bge-m3) and with a key against OpenAI.
/// Spec: spec/memory-action-contract.md.
public struct EmbeddingsConfig: Sendable {
    public var baseURL: String
    public var apiKey: String?
    public var model: String

    public init(baseURL: String, apiKey: String? = nil, model: String) {
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.model = model
    }

    public static func ollama(
        baseURL: String = "http://localhost:11434/v1",
        model: String = "nomic-embed-text"
    ) -> Self {
        .init(baseURL: baseURL, model: model)
    }

    public static func openAI(apiKey: String) -> Self {
        .init(baseURL: "https://api.openai.com/v1", apiKey: apiKey, model: "text-embedding-3-small")
    }
}

/// Text embedded for an item: title + details.
public func embeddingText(_ item: CapturedItem) -> String {
    "\(item.title). \(item.details ?? "")".trimmingCharacters(in: .whitespacesAndNewlines)
}

public struct EmbeddingsClient: Sendable {
    public let config: EmbeddingsConfig

    public init(_ config: EmbeddingsConfig) {
        self.config = config
    }

    public func embed(_ texts: [String]) async throws -> [[Double]] {
        guard !texts.isEmpty else { return [] }

        let base = config.baseURL.hasSuffix("/") ? String(config.baseURL.dropLast()) : config.baseURL
        guard let url = URL(string: "\(base)/embeddings") else {
            throw TranscriptionError.invalidResponse("Invalid base URL: \(config.baseURL)")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let apiKey = config.apiKey, !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(
            withJSONObject: ["model": config.model, "input": texts])

        let json = try await HTTP.requestJSON(request, providerID: "embeddings")
        guard let data = json["data"] as? [[String: Any]], data.count == texts.count else {
            throw TranscriptionError.invalidResponse("Embeddings response missing data array")
        }
        return try data.map { entry in
            guard let embedding = entry["embedding"] as? [Any] else {
                throw TranscriptionError.invalidResponse("Embedding entry missing vector")
            }
            return embedding.compactMap { ($0 as? NSNumber)?.doubleValue }
        }
    }
}
