import { appendAudioFile } from "../audio.js";
import { requestJson, requireText } from "../http.js";
import {
  TranscriptionError,
  type SttProvider,
  type TranscriptionRequest,
  type TranscriptionResult,
} from "../types.js";

export interface OpenAICompatibleConfig {
  /** e.g. https://api.groq.com/openai/v1 or http://127.0.0.1:8080/v1 */
  baseUrl: string;
  /** Optional for localhost servers. */
  apiKey?: string;
  defaultModel: string;
  /** Shown in settings UIs. */
  displayName?: string;
  /** Localhost servers don't need a key; cloud presets do. */
  requiresApiKey?: boolean;
}

export const OPENAI_COMPATIBLE_PRESETS = {
  groq: {
    baseUrl: "https://api.groq.com/openai/v1",
    defaultModel: "whisper-large-v3",
    displayName: "Groq (Whisper)",
    requiresApiKey: true,
  },
  openai: {
    baseUrl: "https://api.openai.com/v1",
    defaultModel: "gpt-4o-mini-transcribe",
    displayName: "OpenAI",
    requiresApiKey: true,
  },
  localServer: {
    baseUrl: "http://127.0.0.1:8080/v1",
    defaultModel: "whisper-1",
    displayName: "Local server (whisper.cpp / faster-whisper)",
    requiresApiKey: false,
  },
} satisfies Record<string, Omit<OpenAICompatibleConfig, "apiKey">>;

/**
 * POST {baseUrl}/audio/transcriptions — covers OpenAI, Groq, and any local
 * OpenAI-compatible whisper server with a single client.
 */
export class OpenAICompatibleStt implements SttProvider {
  readonly id = "openai-compatible";
  readonly displayName: string;

  constructor(private readonly config: OpenAICompatibleConfig) {
    this.displayName = config.displayName ?? "OpenAI-compatible";
  }

  isConfigured(): boolean {
    if (this.config.requiresApiKey === false) return this.config.baseUrl.length > 0;
    return Boolean(this.config.apiKey);
  }

  async transcribe(
    request: TranscriptionRequest,
    options?: { signal?: AbortSignal },
  ): Promise<TranscriptionResult> {
    if (!this.isConfigured()) {
      throw new TranscriptionError("missing_api_key", `${this.displayName} API key not set`, {
        providerId: this.id,
      });
    }

    const model = request.model ?? this.config.defaultModel;
    const form = new FormData();
    await appendAudioFile(form, "file", request.audio);
    form.append("model", model);
    if (request.language && request.language !== "auto") {
      form.append("language", request.language);
    }
    if (request.prompt) {
      form.append("prompt", request.prompt);
    }
    form.append("response_format", "json");

    const headers: Record<string, string> = {};
    if (this.config.apiKey) {
      headers["Authorization"] = `Bearer ${this.config.apiKey}`;
    }

    const started = Date.now();
    const json = (await requestJson(
      `${this.config.baseUrl.replace(/\/$/, "")}/audio/transcriptions`,
      { method: "POST", headers, body: form, signal: options?.signal },
      this.id,
    )) as { text?: unknown };

    return {
      text: requireText(json.text, this.id),
      providerId: this.id,
      model,
      elapsedMs: Date.now() - started,
    };
  }
}
