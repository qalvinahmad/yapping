import {
  EMBEDDINGS_PRESETS,
  EmbeddingsClient,
  embeddingText,
  findRelated,
  type CapturedItem,
} from "@yapping/core";

import { loadVectorCandidates, saveInboxItem, saveLinks, type InboxItem } from "./db";
import type { Settings } from "./settings";

/**
 * Embeddings client resolution: local Ollama (via the same `llmBaseUrl` used
 * for capture) takes priority since it's free and private; OpenAI is the
 * cloud fallback. No configured endpoint/key means Memory stays capture-only
 * (items are saved without vectors, so no auto-linking happens).
 */
export function makeEmbeddingsClient(settings: Settings): EmbeddingsClient | undefined {
  if (settings.llmBaseUrl) {
    return new EmbeddingsClient({ baseUrl: settings.llmBaseUrl, model: "nomic-embed-text" });
  }
  if (settings.openaiApiKey) {
    return new EmbeddingsClient({ ...EMBEDDINGS_PRESETS.openai, apiKey: settings.openaiApiKey });
  }
  return undefined;
}

/**
 * Turn freshly captured intents into persisted inbox items. When the Memory
 * Engine is enabled and an embeddings client is available, each item is
 * embedded and linked to related earlier items (best-effort — a failed
 * embedding call never blocks saving the item itself).
 */
export async function addCapturedItems(
  captured: CapturedItem[],
  settings: Settings,
): Promise<InboxItem[]> {
  const now = new Date().toISOString();
  const embeddings = settings.memoryEnabled ? makeEmbeddingsClient(settings) : undefined;

  const saved: InboxItem[] = [];
  for (let index = 0; index < captured.length; index++) {
    const item = captured[index]!;
    const inboxItem: InboxItem = {
      ...item,
      id: `${Date.now()}-${index}`,
      done: false,
      createdAt: now,
    };

    if (embeddings) {
      try {
        const [vector] = await embeddings.embed([embeddingText(item)]);
        if (vector) {
          inboxItem.vector = vector;
          const candidates = await loadVectorCandidates(inboxItem.id);
          const related = findRelated(vector, candidates);
          await saveLinks(inboxItem.id, related);
        }
      } catch {
        // Memory is best-effort; the captured item is still saved without a vector.
      }
    }

    await saveInboxItem(inboxItem);
    saved.push(inboxItem);
  }
  return saved;
}
