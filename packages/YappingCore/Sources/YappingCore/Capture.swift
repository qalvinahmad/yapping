import Foundation

/// Capture Engine: cleaned transcript → structured intents.
/// Behavior is defined by spec/capture-contract.md — change the spec first.

public enum CapturedKind: String, Codable, CaseIterable, Sendable {
    case task, idea, reminder, journal, note, question, shopping, event
}

public enum CapturedPriority: String, Codable, CaseIterable, Sendable {
    case low, medium, high
}

public struct CapturedItem: Identifiable, Codable, Hashable, Sendable {
    public var id = UUID()
    public let kind: CapturedKind
    public let title: String
    public let details: String?
    /// Date/time as spoken ("Jumat", "besok 15:00") — never computed.
    public let due: String?
    public let person: String?
    public let project: String?
    public let tags: [String]
    public let priority: CapturedPriority?
    /// Journal entries only.
    public let mood: String?

    public init(
        kind: CapturedKind,
        title: String,
        details: String? = nil,
        due: String? = nil,
        person: String? = nil,
        project: String? = nil,
        tags: [String] = [],
        priority: CapturedPriority? = nil,
        mood: String? = nil
    ) {
        self.kind = kind
        self.title = title
        self.details = details
        self.due = due
        self.person = person
        self.project = project
        self.tags = tags
        self.priority = priority
        self.mood = mood
    }
}

/// Generic chat completion used by capture/translate.
/// OpenRouterClient implements it (including keyless local Ollama).
public protocol IntentLlm: Sendable {
    func complete(system: String, user: String, model: String?) async throws -> String
}

private func optionalString(_ value: Any?) -> String? {
    guard let string = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
        !string.isEmpty
    else { return nil }
    return string
}

/// Parse a (possibly sloppy) LLM reply into typed items. Exposed for tests.
public func parseCaptureJSON(_ raw: String) throws -> [CapturedItem] {
    guard let start = raw.firstIndex(of: "{"),
        let end = raw.lastIndex(of: "}"),
        start < end
    else {
        throw TranscriptionError.invalidResponse("Capture LLM returned no JSON object")
    }

    let jsonSlice = String(raw[start ... end])
    guard let data = jsonSlice.data(using: .utf8),
        let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else {
        throw TranscriptionError.invalidResponse("Capture LLM returned unparseable JSON")
    }

    guard let items = parsed["items"] as? [Any] else {
        throw TranscriptionError.invalidResponse("Capture JSON missing items array")
    }

    var result: [CapturedItem] = []
    for entry in items {
        guard let record = entry as? [String: Any] else { continue }
        guard let title = optionalString(record["title"]) else { continue }

        let kind = optionalString(record["kind"])
            .flatMap { CapturedKind(rawValue: $0.lowercased()) } ?? .note
        let priority = optionalString(record["priority"])
            .flatMap { CapturedPriority(rawValue: $0.lowercased()) }

        result.append(
            CapturedItem(
                kind: kind,
                title: title,
                details: optionalString(record["details"]),
                due: optionalString(record["due"]),
                person: optionalString(record["person"]),
                project: optionalString(record["project"]),
                tags: (record["tags"] as? [Any])?.compactMap { $0 as? String } ?? [],
                priority: priority,
                mood: optionalString(record["mood"])))
    }
    return result
}

/// Extract structured intents from a cleaned transcript.
/// Empty text returns [] without calling the LLM.
public func extractIntents(
    _ text: String,
    llm: any IntentLlm,
    model: String? = nil
) async throws -> [CapturedItem] {
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
    let reply = try await llm.complete(system: Prompts.captureSystem, user: text, model: model)
    return try parseCaptureJSON(reply)
}
