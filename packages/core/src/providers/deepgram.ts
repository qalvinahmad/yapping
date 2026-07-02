import { audioToBlob } from "../audio.js";
import { requestJson, requireText } from "../http.js";
import {
  TranscriptionError,
  type ModelOption,
  type SttProvider,
  type TranscriptionRequest,
  type TranscriptionResult,
} from "../types.js";

export const DEEPGRAM_MODELS: ModelOption[] = [
  { id: "nova-3", name: "Nova-3", description: "Best general ASR, noisy/multi-speaker audio" },
  { id: "nova-2", name: "Nova-2", description: "Wider language coverage, filler words" },
  { id: "flux", name: "Flux", description: "Streaming model, English only" },
];

/** UI id → API id mapping (from the spec). */
function apiModelId(modelId: string): string {
  return modelId === "flux" ? "flux-general-en" : modelId;
}

export interface DeepgramConfig {
  apiKey?: string;
  defaultModel?: string;
}

/** POST https://api.deepgram.com/v1/listen with the raw audio bytes as body. */
export class DeepgramStt implements SttProvider {
  readonly id = "deepgram";
  readonly displayName = "Deepgram";

  constructor(private readonly config: DeepgramConfig) {}

  isConfigured(): boolean {
    return Boolean(this.config.apiKey);
  }

  async transcribe(
    request: TranscriptionRequest,
    options?: { signal?: AbortSignal },
  ): Promise<TranscriptionResult> {
    if (!this.isConfigured()) {
      throw new TranscriptionError("missing_api_key", "Deepgram API key not set", {
        providerId: this.id,
      });
    }

    const model = request.model ?? this.config.defaultModel ?? "nova-3";
    const params = new URLSearchParams({
      model: apiModelId(model),
      smart_format: "true",
    });
    if (request.language && request.language !== "auto") {
      params.set("language", request.language);
    }

    const blob = await audioToBlob(request.audio);
    const started = Date.now();
    const json = (await requestJson(
      `https://api.deepgram.com/v1/listen?${params.toString()}`,
      {
        method: "POST",
        headers: {
          Authorization: `Token ${this.config.apiKey}`,
          "Content-Type": request.audio.mimeType,
        },
        body: blob,
        signal: options?.signal,
      },
      this.id,
    )) as {
      results?: { channels?: Array<{ alternatives?: Array<{ transcript?: unknown }> }> };
    };

    const transcript = json.results?.channels?.[0]?.alternatives?.[0]?.transcript;
    return {
      text: requireText(transcript, this.id),
      providerId: this.id,
      model,
      elapsedMs: Date.now() - started,
    };
  }
}
