import Foundation
import YappingCore

/// Embeddings client resolution: local Ollama (via the same `llmBaseURL` used
/// for capture) takes priority since it's free and private; OpenAI is the
/// cloud fallback. No configured endpoint/key means Memory stays capture-only
/// (items are saved without vectors, so no auto-linking happens).
func makeEmbeddingsClient(_ settings: AppSettings) -> EmbeddingsClient? {
    if !settings.llmBaseURL.isEmpty {
        return EmbeddingsClient(.ollama(baseURL: settings.llmBaseURL))
    }
    if !settings.openaiApiKey.isEmpty {
        return EmbeddingsClient(.openAI(apiKey: settings.openaiApiKey))
    }
    return nil
}

/// Turn freshly captured intents into persisted inbox entries. When the
/// Memory Engine is enabled and an embeddings client is available, each item
/// is embedded and linked to related earlier items (best-effort — a failed
/// embedding call never blocks saving the item itself).
func addCapturedItems(
    _ store: MemoryStore, _ captured: [CapturedItem], _ settings: AppSettings
) async -> [InboxEntry] {
    let now = Date()
    let embeddings = settings.memoryEnabled ? makeEmbeddingsClient(settings) : nil

    var saved: [InboxEntry] = []
    for item in captured {
        var entry = InboxEntry(id: UUID().uuidString, item: item, done: false, createdAt: now)

        if let embeddings {
            if let vectors = try? await embeddings.embed([embeddingText(item)]),
                let vector = vectors.first
            {
                entry.vector = vector
                let candidates = store.vectorCandidates(excludeId: entry.id)
                let related = findRelated(vector, candidates)
                store.saveLinks(entry.id, related)
            }
        }

        store.upsert(entry)
        saved.append(entry)
    }
    return saved
}
