import type { CapturedItem } from "./capture.js";
import { requestJson } from "./http.js";
import { TranscriptionError } from "./types.js";

/**
 * OpenAI-compatible /embeddings client. Works keyless against local Ollama
 * (nomic-embed-text, bge-m3) and with a key against OpenAI.
 * Spec: spec/memory-action-contract.md.
 */
export interface EmbeddingsConfig {
  baseUrl: string;
  apiKey?: string;
  model: string;
}

export const EMBEDDINGS_PRESETS = {
  ollama: { baseUrl: "http://localhost:11434/v1", model: "nomic-embed-text" },
  openai: { baseUrl: "https://api.openai.com/v1", model: "text-embedding-3-small" },
} satisfies Record<string, Omit<EmbeddingsConfig, "apiKey">>;

/** Text embedded for an item: title + details. */
export function embeddingText(item: CapturedItem): string {
  return `${item.title}. ${item.details ?? ""}`.trim();
}

export class EmbeddingsClient {
  constructor(private readonly config: EmbeddingsConfig) {}

  async embed(texts: string[], options?: { signal?: AbortSignal }): Promise<number[][]> {
    if (texts.length === 0) return [];
    const headers: Record<string, string> = { "Content-Type": "application/json" };
    if (this.config.apiKey) headers["Authorization"] = `Bearer ${this.config.apiKey}`;

    const base = this.config.baseUrl.replace(/\/$/, "");
    const json = (await requestJson(
      `${base}/embeddings`,
      {
        method: "POST",
        headers,
        body: JSON.stringify({ model: this.config.model, input: texts }),
        signal: options?.signal,
      },
      "embeddings",
    )) as { data?: Array<{ embedding?: unknown; index?: number }> };

    if (!Array.isArray(json.data) || json.data.length !== texts.length) {
      throw new TranscriptionError(
        "invalid_response",
        "Embeddings response missing data array",
      );
    }
    return json.data.map((entry) => {
      if (!Array.isArray(entry.embedding)) {
        throw new TranscriptionError("invalid_response", "Embedding entry missing vector");
      }
      return entry.embedding as number[];
    });
  }
}
