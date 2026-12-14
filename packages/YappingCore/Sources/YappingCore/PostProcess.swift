import Foundation

/// Standalone disfluencies stripped by default (word-boundary, case-insensitive).
public let defaultFillerWords = ["uh", "uhh", "um", "umm", "er", "err", "hmm", "mmm",
    "ehm", "emm", "eee"]

/// Remove filler words and tidy the leftover punctuation gaps
/// (", ," / doubled spaces / leading commas).
public func removeFillerWords(_ text: String, extraFillers: [String] = []) -> String {
    let fillers = (defaultFillerWords + extraFillers)
        .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        .map { NSRegularExpression.escapedPattern(for: $0) }
    guard !fillers.isEmpty else {
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var result = text
    let replacements: [(pattern: String, template: String)] = [
        ("\\b(?:\(fillers.joined(separator: "|")))\\b[,.]?\\s*", ""),
        ("\\s{2,}", " "),
        ("\\s+([,.!?;:])", "$1"),
        ("([,.!?;:])[,;]+", "$1"),
        ("^[\\s,.;:]+", ""),
        ("[\\s,;]+$", ""),
    ]
    for (pattern, template) in replacements {
        guard
            let regex = try? NSRegularExpression(
                pattern: pattern, options: [.caseInsensitive])
        else { continue }
        result = regex.stringByReplacingMatches(
            in: result,
            range: NSRange(result.startIndex..., in: result),
            withTemplate: template)
    }
    return result.trimmingCharacters(in: .whitespacesAndNewlines)
}

/// Apply the user's personal dictionary: whole-word, case-insensitive,
/// first match wins.
public func applyDictionary(_ text: String, rules: [DictionaryRule]) -> String {
    var result = text
    for rule in rules {
        let from = rule.from.trimmingCharacters(in: .whitespaces)
        guard !from.isEmpty else { continue }
        // \b only works next to word characters; drop it when the rule's edge
        // is punctuation (e.g. "c++") so those rules still match.
        let lead = from.first!.isLetter || from.first!.isNumber || from.first! == "_" ? "\\b" : ""
        let last = from.last!
        let tail = last.isLetter || last.isNumber || last == "_" ? "\\b" : ""
        let pattern = lead + NSRegularExpression.escapedPattern(for: from) + tail
        guard
            let regex = try? NSRegularExpression(
                pattern: pattern, options: [.caseInsensitive])
        else { continue }
        result = regex.stringByReplacingMatches(
            in: result,
            range: NSRange(result.startIndex..., in: result),
            withTemplate: NSRegularExpression.escapedTemplate(for: rule.to))
    }
    return result
}

/// An LLM that can polish dictation text (e.g. OpenRouterClient).
public protocol CleanupLlm: Sendable {
    func cleanup(_ text: String, model: String?) async throws -> String
}

/// Pipeline order is fixed by the spec: fillers → dictionary → optional LLM.
public func postProcess(
    _ text: String,
    extraFillers: [String] = [],
    dictionary: [DictionaryRule] = [],
    llm: (any CleanupLlm)? = nil,
    llmModel: String? = nil
) async throws -> String {
    var result = removeFillerWords(text, extraFillers: extraFillers)
    result = applyDictionary(result, rules: dictionary)
    if let llm, !result.isEmpty {
        do {
            let cleaned = try await llm.cleanup(result, model: llmModel)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty { result = cleaned }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // Best-effort: a failed polish must never lose the dictation.
        }
    }
    return result
}
