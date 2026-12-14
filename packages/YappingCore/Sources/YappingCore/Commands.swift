import Foundation

/// Voice Commands: deterministic (non-LLM) pattern matching over the raw
/// transcription, run before post-processing/Capture. Opt-in — see
/// spec/commands-contract.md for why raw text and why opt-in.
public enum VoiceCommand: Sendable, Equatable {
    case addTask(title: String)
    case search(query: String)
    case summarize
}

private func firstMatch(_ pattern: String, in text: String) -> String? {
    guard
        let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    else { return nil }
    let range = NSRange(text.startIndex..., in: text)
    guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges > 1,
        let groupRange = Range(match.range(at: 1), in: text)
    else { return nil }
    return String(text[groupRange])
}

private func matches(_ pattern: String, _ text: String) -> Bool {
    guard
        let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    else { return false }
    let range = NSRange(text.startIndex..., in: text)
    return regex.firstMatch(in: text, range: range) != nil
}

/// Match an explicit voice command. Nil means: treat as normal dictation.
public func matchVoiceCommand(_ text: String) -> VoiceCommand? {
    // Speech engines punctuate ("Summarize."); that is not part of the command.
    let input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        .replacingOccurrences(of: #"[\s.,!?…。]+$"#, with: "", options: .regularExpression)
    guard !input.isEmpty else { return nil }

    if let raw = firstMatch(#"^(?:tambah|buat|bikin)\s+tugas\b[:,.\-]?\s*(.+)$"#, in: input)
        ?? firstMatch(#"^add\s+(?:a\s+)?task\b[:,.\-]?\s*(.+)$"#, in: input)
    {
        let title = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty { return .addTask(title: title) }
    }

    if let raw = firstMatch(#"^(?:cari|carikan)(?:\s+catatan)?\b[:,.\-]?\s*(.+)$"#, in: input)
        ?? firstMatch(#"^search[:,.]?\s+(?:for\s+)?(.+)$"#, in: input)
    {
        let query = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty { return .search(query: query) }
    }

    if matches(#"^(?:ringkas|rangkum)(?:\s+.*)?$"#, input)
        || matches(#"^summarize(?:\s+.*)?$"#, input)
    {
        return .summarize
    }

    return nil
}
