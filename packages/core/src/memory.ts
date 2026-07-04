/**
 * Vector math + auto-linking (knowledge graph v1). Pure functions —
 * storage lives app-side. Spec: spec/memory-action-contract.md.
 */

export function cosineSimilarity(a: number[], b: number[]): number {
  if (a.length === 0 || b.length === 0 || a.length !== b.length) return 0;
  let dot = 0;
  let normA = 0;
  let normB = 0;
  for (let i = 0; i < a.length; i++) {
    const x = a[i] as number;
    const y = b[i] as number;
    dot += x * y;
    normA += x * x;
    normB += y * y;
  }
  if (normA === 0 || normB === 0) return 0;
  return dot / (Math.sqrt(normA) * Math.sqrt(normB));
}

export interface VectorCandidate {
  id: string;
  vector: number[];
}

export interface RelatedItem {
  id: string;
  score: number;
}

/**
 * Rank stored vectors against a new one. Callers must not include the new
 * item itself in `candidates`.
 */
export function findRelated(
  vector: number[],
  candidates: VectorCandidate[],
  options?: { threshold?: number; limit?: number },
): RelatedItem[] {
  const threshold = options?.threshold ?? 0.6;
  const limit = options?.limit ?? 3;
  return candidates
    .map((candidate) => ({ id: candidate.id, score: cosineSimilarity(vector, candidate.vector) }))
    .filter((entry) => entry.score >= threshold)
    .sort((a, b) => b.score - a.score)
    .slice(0, limit);
}
