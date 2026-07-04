import Foundation

/// Vector math + auto-linking (knowledge graph v1). Pure functions —
/// storage lives app-side. Spec: spec/memory-action-contract.md.

public func cosineSimilarity(_ a: [Double], _ b: [Double]) -> Double {
    guard !a.isEmpty, !b.isEmpty, a.count == b.count else { return 0 }
    var dot = 0.0
    var normA = 0.0
    var normB = 0.0
    for i in 0 ..< a.count {
        dot += a[i] * b[i]
        normA += a[i] * a[i]
        normB += b[i] * b[i]
    }
    guard normA > 0, normB > 0 else { return 0 }
    return dot / (normA.squareRoot() * normB.squareRoot())
}

public struct VectorCandidate: Sendable {
    public let id: String
    public let vector: [Double]

    public init(id: String, vector: [Double]) {
        self.id = id
        self.vector = vector
    }
}

public struct RelatedItem: Sendable, Equatable {
    public let id: String
    public let score: Double
}

/// Rank stored vectors against a new one. Callers must not include the new
/// item itself in `candidates`.
public func findRelated(
    _ vector: [Double],
    _ candidates: [VectorCandidate],
    threshold: Double = 0.6,
    limit: Int = 3
) -> [RelatedItem] {
    candidates
        .map { RelatedItem(id: $0.id, score: cosineSimilarity(vector, $0.vector)) }
        .filter { $0.score >= threshold }
        .sorted { $0.score > $1.score }
        .prefix(limit)
        .map { $0 }
}
