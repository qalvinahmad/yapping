import {
  DeepgramStt,
  ElevenLabsStt,
  extractIntents,
  matchVoiceCommand,
  OPENAI_COMPATIBLE_PRESETS,
  OpenAICompatibleStt,
  OpenRouterClient,
  postProcess,
  type CapturedItem,
  type SttProvider,
  type VoiceCommand,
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
  /** Structured intents from the Capture Engine (empty when capture is off). */
  captured: CapturedItem[];
  /** Instant Translation output (undefined when translation is off or fails). */
  translatedText?: string;
  /**
   * Set when the raw transcript matched an explicit Voice Command. When
   * present, `text` is the raw utterance and cleanup/capture/translation
   * were skipped — the caller executes the command instead of showing a
   * normal dictation result.
   */
  command?: VoiceCommand;
}

/**
 * LLM client for cleanup/capture. `llmBaseUrl` points at any OpenAI-compatible
 * chat endpoint (e.g. local Ollama http://localhost:11434/v1, keyless);
 * empty means OpenRouter with the user's key.
 */
export function makeLlm(settings: Settings): OpenRouterClient | undefined {
  if (settings.llmBaseUrl) {
    return new OpenRouterClient({
      apiKey: settings.openrouterApiKey || undefined,
      baseUrl: settings.llmBaseUrl,
      appTitle: "Yapping",
      defaultLlmModel: "qwen3:8b",
    });
  }
  if (settings.openrouterApiKey) {
    return new OpenRouterClient({ apiKey: settings.openrouterApiKey, appTitle: "Yapping" });
  }
  return undefined;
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

  // Voice Commands: checked on the raw transcript, before any processing —
  // see spec/commands-contract.md for why. A match skips cleanup/capture/
  // translation entirely; the caller executes the command instead.
  if (settings.commandsEnabled) {
    const command = matchVoiceCommand(text);
    if (command) {
      return { text, providerLabel: settings.provider, captured: [], command };
    }
  }

  // Offline steps always run; LLM polish only when enabled and configured.
  const llm = makeLlm(settings);
  if (settings.llmCleanup && llm) onProgress?.("Polishing with LLM…");
  text = await postProcess(text, { llm: settings.llmCleanup ? llm : undefined });

  // Capture Engine: transcript → structured intents for the AI Inbox.
  // Runs on the original-language text — translation (below) never affects
  // what gets captured, so Inbox items keep the speaker's language.
  let captured: CapturedItem[] = [];
  if (settings.captureEnabled && llm) {
    onProgress?.("Extracting tasks & ideas…");
    try {
      captured = await extractIntents(text, llm);
    } catch {
      // Capture is best-effort; the dictation result must never be lost to it.
    }
  }

  // Instant Translation: best-effort — a failed call just omits translatedText.
  let translatedText: string | undefined;
  if (settings.translateEnabled && llm) {
    onProgress?.(`Translating to ${settings.translateTargetLanguage}…`);
    try {
      translatedText = await llm.translate(text, settings.translateTargetLanguage);
    } catch {
      // Fall back to showing only the original text.
    }
  }

  return { text, providerLabel: settings.provider, captured, translatedText };
}
