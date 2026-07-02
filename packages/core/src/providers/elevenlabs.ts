import { appendAudioFile } from "../audio.js";
import { requestJson, requireText } from "../http.js";
import {
  TranscriptionError,
  type ModelOption,
  type SttProvider,
  type TranscriptionRequest,
  type TranscriptionResult,
} from "../types.js";

export const ELEVENLABS_MODELS: ModelOption[] = [
  { id: "scribe_v2", name: "Scribe v2", description: "Latest speech recognition model" },
  { id: "scribe_v1", name: "Scribe v1", description: "Previous generation" },
];

export interface ElevenLabsConfig {
  apiKey?: string;
  defaultModel?: string;
}

/** POST https://api.elevenlabs.io/v1/speech-to-text (multipart). */
export class ElevenLabsStt implements SttProvider {
  readonly id = "elevenlabs";
  readonly displayName = "ElevenLabs";

  constructor(private readonly config: ElevenLabsConfig) {}

  isConfigured(): boolean {
    return Boolean(this.config.apiKey);
  }

  async transcribe(
    request: TranscriptionRequest,
    options?: { signal?: AbortSignal },
  ): Promise<TranscriptionResult> {
    if (!this.isConfigured()) {
      throw new TranscriptionError("missing_api_key", "ElevenLabs API key not set", {
        providerId: this.id,
      });
    }

    const model = request.model ?? this.config.defaultModel ?? "scribe_v2";
    const form = new FormData();
    await appendAudioFile(form, "file", request.audio);
    form.append("model_id", model);
    if (request.language && request.language !== "auto") {
      form.append("language_code", request.language);
    }

    const started = Date.now();
    const json = (await requestJson(
      "https://api.elevenlabs.io/v1/speech-to-text",
      {
        method: "POST",
        headers: { "xi-api-key": this.config.apiKey as string },
        body: form,
        signal: options?.signal,
      },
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
