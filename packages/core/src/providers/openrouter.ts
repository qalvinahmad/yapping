import { audioToBase64, openRouterAudioFormat } from "../audio.js";
import type { IntentLlm } from "../capture.js";
import { requestJson, requireText } from "../http.js";
import {
  CLEANUP_SYSTEM_PROMPT,
  SUMMARY_SYSTEM_PROMPT,
  TRANSLATE_SYSTEM_PROMPT,
} from "../prompts.js";
import {
  TranscriptionError,
  type SttProvider,
  type TranscriptionRequest,
  type TranscriptionResult,
} from "../types.js";

const OPENROUTER_BASE_URL = "https://openrouter.ai/api/v1";

const TRANSCRIBE_INSTRUCTION =
  "Transcribe this audio verbatim in its original language. " +
  "Return ONLY the transcription text with sensible punctuation — " +
  "no preamble, no quotes, no commentary.";

export interface OpenRouterConfig {
  apiKey?: string;
  /** Audio-capable chat model for STT. */
  defaultSttModel?: string;
  /** Text model for cleanup/summaries. */
  defaultLlmModel?: string;
  /** Optional attribution headers (OpenRouter ranks apps by these). */
  appUrl?: string;
  appTitle?: string;
  /** Point at another OpenAI-compatible chat endpoint (e.g. Ollama) for LLM calls. */
  baseUrl?: string;
}

/**
 * OpenRouter has no /audio/transcriptions endpoint. STT goes through
 * audio-capable chat models via `input_audio` content parts (wav/mp3 base64).
 * The same client doubles as the LLM backend for cleanup and summaries.
 */
export class OpenRouterClient implements SttProvider, IntentLlm {
  readonly id = "openrouter";
  readonly displayName = "OpenRouter";

  constructor(private readonly config: OpenRouterConfig) {}

  isConfigured(): boolean {
    return Boolean(this.config.apiKey);
  }

  private get baseUrl(): string {
    return (this.config.baseUrl ?? OPENROUTER_BASE_URL).replace(/\/$/, "");
  }

  private headers(): Record<string, string> {
    const headers: Record<string, string> = {
      "Content-Type": "application/json",
    };
    if (this.config.apiKey) {
      headers["Authorization"] = `Bearer ${this.config.apiKey}`;
    }
    if (this.config.appUrl) headers["HTTP-Referer"] = this.config.appUrl;
    if (this.config.appTitle) headers["X-Title"] = this.config.appTitle;
    return headers;
  }

  private async chat(
    body: Record<string, unknown>,
    signal?: AbortSignal,
  ): Promise<string> {
    const json = (await requestJson(
      `${this.baseUrl}/chat/completions`,
      {
        method: "POST",
        headers: this.headers(),
        body: JSON.stringify(body),
        signal,
      },
      this.id,
    )) as { choices?: Array<{ message?: { content?: unknown } }> };

    return requireText(json.choices?.[0]?.message?.content, this.id);
  }

  async transcribe(
    request: TranscriptionRequest,
    options?: { signal?: AbortSignal },
  ): Promise<TranscriptionResult> {
    if (!this.isConfigured()) {
      throw new TranscriptionError("missing_api_key", "OpenRouter API key not set", {
        providerId: this.id,
      });
    }

    const model = request.model ?? this.config.defaultSttModel ?? "google/gemini-2.5-flash";
    const base64 = await audioToBase64(request.audio);
    const languageHint =
      request.language && request.language !== "auto"
        ? ` The audio language is "${request.language}".`
        : "";

    const started = Date.now();
    const text = await this.chat(
      {
        model,
        temperature: 0,
        messages: [
          {
            role: "user",
            content: [
              { type: "text", text: TRANSCRIBE_INSTRUCTION + languageHint },
              {
                type: "input_audio",
                input_audio: {
                  data: base64,
                  format: openRouterAudioFormat(request.audio.mimeType),
                },
              },
            ],
          },
        ],
      },
      options?.signal,
    );

    return { text, providerId: this.id, model, elapsedMs: Date.now() - started };
  }

  /**
   * Generic system+user chat call (capture engine, custom prompts). Unlike
   * `transcribe`, this works keyless so local Ollama endpoints just work.
   */
  async complete(
    system: string,
    user: string,
    options?: { model?: string; signal?: AbortSignal; temperature?: number },
  ): Promise<string> {
    const model = options?.model ?? this.config.defaultLlmModel ?? "google/gemini-2.5-flash";
    return this.chat(
      {
        model,
        temperature: options?.temperature ?? 0,
        messages: [
          { role: "system", content: system },
          { role: "user", content: user },
        ],
      },
      options?.signal,
    );
  }

  /** Grammar/punctuation polish. Uses spec/prompts/cleanup.md. */
  async cleanup(text: string, options?: { model?: string; signal?: AbortSignal }): Promise<string> {
    return this.complete(CLEANUP_SYSTEM_PROMPT, text, { ...options, temperature: 0.2 });
  }

  /** Translate to a target language. Uses spec/prompts/translate.md. */
  async translate(
    text: string,
    targetLanguage: string,
    options?: { model?: string; signal?: AbortSignal },
  ): Promise<string> {
    const system = TRANSLATE_SYSTEM_PROMPT.replace("{{TARGET}}", targetLanguage);
    return this.complete(system, text, { ...options, temperature: 0.2 });
  }

  /** Structured notes from a long transcript. Uses spec/prompts/summary.md. */
  async summarize(
    transcript: string,
    options?: { model?: string; signal?: AbortSignal },
  ): Promise<string> {
    return this.complete(SUMMARY_SYSTEM_PROMPT, transcript, { ...options, temperature: 0.3 });
  }
}
