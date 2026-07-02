import {
  DeepgramStt,
  ElevenLabsStt,
  OPENAI_COMPATIBLE_PRESETS,
  OpenAICompatibleStt,
  OpenRouterClient,
  postProcess,
  type SttProvider,
} from "@yapping/core";

import { transcribeLocally, type LocalProgress } from "./localWhisper.js";
import type { Settings } from "./settings.js";

function cloudProvider(settings: Settings): SttProvider {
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
    case "local-server":
      return new OpenAICompatibleStt({
        ...OPENAI_COMPATIBLE_PRESETS.localServer,
        baseUrl: settings.localServerUrl,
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
    default:
      throw new Error(`Not a cloud provider: ${settings.provider}`);
  }
}

export interface TranscribeOutcome {
  text: string;
  providerLabel: string;
}

export async function transcribeBlob(
  blob: Blob,
  mimeType: string,
  settings: Settings,
  onProgress?: LocalProgress,
): Promise<TranscribeOutcome> {
  let text: string;
  if (settings.provider === "local-browser") {
    text = await transcribeLocally(blob, settings.language, onProgress);
  } else {
    onProgress?.("Uploading to provider…");
    const provider = cloudProvider(settings);
    const result = await provider.transcribe({
      audio: { kind: "blob", blob, fileName: "dictation.webm", mimeType },
      language: settings.language,
    });
    text = result.text;
  }

  // Offline steps always run; LLM polish only when enabled and a key exists.
  const llm =
    settings.llmCleanup && settings.openrouterApiKey
      ? new OpenRouterClient({ apiKey: settings.openrouterApiKey, appTitle: "Yapping" })
      : undefined;
  if (llm) onProgress?.("Polishing with LLM…");
  text = await postProcess(text, { llm });

  return { text, providerLabel: settings.provider };
}
