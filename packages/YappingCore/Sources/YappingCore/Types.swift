import Foundation

/// Core types. Mirrors spec/provider-contract.md — change the spec first,
/// then this package, packages/core (TS), and packages/yapping_core (Dart).

/// Audio input for transcription.
public enum AudioSource: Sendable {
    case data(Data, fileName: String, mimeType: String)
    case fileURL(URL, fileName: String, mimeType: String)

    public var fileName: String {
        switch self {
        case let .data(_, fileName, _), let .fileURL(_, fileName, _): return fileName
        }
    }

    public var mimeType: String {
        switch self {
        case let .data(_, _, mimeType), let .fileURL(_, _, mimeType): return mimeType
        }
    }

    /// Resolve to raw bytes.
    public func bytes() throws -> Data {
        switch self {
        case let .data(data, _, _):
            return data
        case let .fileURL(url, _, _):
            do {
                return try Data(contentsOf: url)
            } catch {
                throw TranscriptionError.invalidResponse(
                    "Could not read audio file at \(url.path): \(error.localizedDescription)")
            }
        }
    }
}

public struct TranscriptionRequest: Sendable {
    public var audio: AudioSource
    /// Provider-specific model id; provider default used when nil.
    public var model: String?
    /// "auto" (default) omits the language parameter; otherwise an ISO/BCP-47 code.
    public var language: String
    /// Optional biasing prompt, passed through when the provider supports it.
    public var prompt: String?

    public init(
        audio: AudioSource,
        model: String? = nil,
        language: String = "auto",
        prompt: String? = nil
    ) {
        self.audio = audio
        self.model = model
        self.language = language
        self.prompt = prompt
    }
}

public struct TranscriptionResult: Sendable {
    public let text: String
    public let providerID: String
    public let model: String
    public let elapsedMs: Int

    public init(text: String, providerID: String, model: String, elapsedMs: Int) {
        self.text = text
        self.providerID = providerID
        self.model = model
        self.elapsedMs = elapsedMs
    }
}

public protocol SttProvider: Sendable {
    var id: String { get }
    var displayName: String { get }
    var isConfigured: Bool { get }
    func transcribe(_ request: TranscriptionRequest) async throws -> TranscriptionResult
}

/// Unified error taxonomy with the spec's fallback policy.
public enum TranscriptionError: Error, LocalizedError, Sendable {
    case timeout(provider: String)
    case network(String)
    case api(statusCode: Int, message: String)
    case missingAPIKey(provider: String)
    case emptyTranscription(provider: String)
    case invalidResponse(String)

    /// Retry through a secondary provider only when it could plausibly succeed.
    public var shouldTryFallback: Bool {
        switch self {
        case .timeout, .network:
            return true
        case let .api(statusCode, _):
            return statusCode == 429 || statusCode >= 500
        case .missingAPIKey, .emptyTranscription, .invalidResponse:
            return false
        }
    }

    public var errorDescription: String? {
        switch self {
        case let .timeout(provider): return "\(provider) did not respond in time"
        case let .network(message): return "Network error: \(message)"
        case let .api(statusCode, message): return "API error (\(statusCode)): \(message)"
        case let .missingAPIKey(provider): return "\(provider) API key not set"
        case let .emptyTranscription(provider): return "\(provider) returned empty text"
        case let .invalidResponse(message): return message
        }
    }
}

public struct ModelOption: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let description: String

    public init(id: String, name: String, description: String) {
        self.id = id
        self.name = name
        self.description = description
    }
}

public struct DictionaryRule: Hashable, Codable, Sendable {
    public var from: String
    public var to: String

    public init(from: String, to: String) {
        self.from = from
        self.to = to
    }
}

/// A single dictation history entry; persistence is app-side.
public struct HistoryEntry: Identifiable, Codable, Sendable {
    public let id: String
    public let text: String
    public let providerID: String
    public let model: String
    public let createdAt: Date
    public var favorite: Bool

    public init(
        id: String,
        text: String,
        providerID: String,
        model: String,
        createdAt: Date,
        favorite: Bool = false
    ) {
        self.id = id
        self.text = text
        self.providerID = providerID
        self.model = model
        self.createdAt = createdAt
        self.favorite = favorite
    }
}
