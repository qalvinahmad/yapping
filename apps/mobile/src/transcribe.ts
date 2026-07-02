import {
  DeepgramStt,
  ElevenLabsStt,
  OPENAI_COMPATIBLE_PRESETS,
  OpenAICompatibleStt,
  OpenRouterClient,
  postProcess,
  transcribeWithFallback,
  type SttProvider,
} from "@yapping/core";

import type { Settings } from "./settings";

function buildProvider(settings: Settings): SttProvider {
  switch (settings.provider) {
    case "groq":
      return new OpenAICompatibleStt({
        ...OPENAI_COMPATIBLE_PRESETS.groq,
        apiKey: settings.groqApiKey,
      });
    case "openai":
      return new OpenAICompatibleStt({
        ...OPENAI_COMPATIBLE_PRESETS.openai,
        apiKey: settings.openaiApiKey,
      });
    case "deepgram":
      return new DeepgramStt({ apiKey: settings.deepgramApiKey });
    case "elevenlabs":
      return new ElevenLabsStt({ apiKey: settings.elevenlabsApiKey });
    case "openrouter":
      return new OpenRouterClient({
        apiKey: settings.openrouterApiKey,
        appTitle: "Yapping",
      });
  }
}

export function missingKey(settings: Settings): boolean {
  switch (settings.provider) {
    case "groq":
      return !settings.groqApiKey;
    case "openai":
      return !settings.openaiApiKey;
    case "deepgram":
      return !settings.deepgramApiKey;
    case "elevenlabs":
      return !settings.elevenlabsApiKey;
    case "openrouter":
      return !settings.openrouterApiKey;
  }
}

/**
 * Transcribe a recorded file by URI (expo-audio output, .m4a), then run the
 * shared post-processing pipeline.
 *
 * Note: OpenRouter input_audio only accepts wav/mp3 — expo-audio records AAC,
 * so on this app OpenRouter works best as the LLM-cleanup backend while a
 * dedicated STT provider does the transcription.
 */
export async function transcribeUri(uri: string, settings: Settings): Promise<string> {
  const provider = buildProvider(settings);
  const result = await transcribeWithFallback(
    {
      audio: {
        kind: "fileUri",
        uri,
        fileName: "dictation.m4a",
        mimeType: "audio/m4a",
      },
      language: settings.language,
    },
    { primary: provider },
  );

  const llm =
    settings.llmCleanup && settings.openrouterApiKey
      ? new OpenRouterClient({ apiKey: settings.openrouterApiKey, appTitle: "Yapping" })
      : undefined;
  return postProcess(result.text, { llm });
}
