import 'dart:math';

/// Vector math + auto-linking (knowledge graph v1). Pure functions —
/// storage lives app-side. Spec: spec/memory-action-contract.md.

double cosineSimilarity(List<double> a, List<double> b) {
  if (a.isEmpty || b.isEmpty || a.length != b.length) return 0;
  var dot = 0.0;
  var normA = 0.0;
  var normB = 0.0;
  for (var i = 0; i < a.length; i++) {
    dot += a[i] * b[i];
    normA += a[i] * a[i];
    normB += b[i] * b[i];
  }
  if (normA == 0 || normB == 0) return 0;
  return dot / (sqrt(normA) * sqrt(normB));
}

class VectorCandidate {
  final String id;
  final List<double> vector;

  const VectorCandidate({required this.id, required this.vector});
}

class RelatedItem {
  final String id;
  final double score;

  const RelatedItem({required this.id, required this.score});
}

/// Rank stored vectors against a new one. Callers must not include the new
/// item itself in [candidates].
List<RelatedItem> findRelated(
  List<double> vector,
  List<VectorCandidate> candidates, {
  double threshold = 0.6,
  int limit = 3,
}) {
  final ranked = candidates
      .map((c) => RelatedItem(id: c.id, score: cosineSimilarity(vector, c.vector)))
      .where((r) => r.score >= threshold)
      .toList()
    ..sort((a, b) => b.score.compareTo(a.score));
  return ranked.take(limit).toList();
}
