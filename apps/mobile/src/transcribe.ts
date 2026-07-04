import {
  DeepgramStt,
  ElevenLabsStt,
  extractIntents,
  matchVoiceCommand,
  OPENAI_COMPATIBLE_PRESETS,
  OpenAICompatibleStt,
  OpenRouterClient,
  postProcess,
  transcribeWithFallback,
  type CapturedItem,
  type SttProvider,
  type VoiceCommand,
} from "@yapping/core";

import { localWhisperUnavailableReason, transcribeLocally } from "./localWhisper";
import type { Settings } from "./settings";

function buildProvider(settings: Settings): SttProvider {
  switch (settings.provider) {
    case "local":
      throw new Error("local provider is handled by transcribeUri directly");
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
    case "local":
      return false;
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

/** Non-null when the local provider cannot run on this device/build. */
export function localUnavailableReason(settings: Settings): string | null {
  return settings.provider === "local" ? localWhisperUnavailableReason() : null;
}

/**
 * LLM client for cleanup/capture. `llmBaseUrl` points at any OpenAI-compatible
 * chat endpoint (e.g. Ollama on the LAN, keyless); empty means OpenRouter with
 * the user's key.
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

export interface TranscribeOutcome {
  text: string;
  /** Structured intents from the Capture Engine (empty when capture is off). */
  captured: CapturedItem[];
  /** Instant Translation output (undefined when translation is off or fails). */
  translatedText?: string;
  /**
   * Set when the raw transcript matched an explicit Voice Command. When
   * present, `text` is the raw utterance and cleanup/capture/translation
   * were skipped — the caller executes the command instead.
   */
  command?: VoiceCommand;
}

/**
 * Transcribe a recorded file by URI, then run the shared post-processing
 * pipeline. Cloud providers receive the m4a recording; the local provider
 * expects a WAV recording (App.tsx switches recording options for it).
 *
 * Note: OpenRouter input_audio only accepts wav/mp3 — with the default m4a
 * recording OpenRouter works best as the LLM-cleanup backend while a
 * dedicated STT provider does the transcription.
 */
export async function transcribeUri(
  uri: string,
  settings: Settings,
  onStatus?: (status: string) => void,
): Promise<TranscribeOutcome> {
  let text: string;
  if (settings.provider === "local") {
    text = await transcribeLocally(uri, settings.language, onStatus);
  } else {
    const provider = buildProvider(settings);
    const isWav = uri.toLowerCase().endsWith(".wav");
    const result = await transcribeWithFallback(
      {
        audio: {
          kind: "fileUri",
          uri,
          fileName: isWav ? "dictation.wav" : "dictation.m4a",
          mimeType: isWav ? "audio/wav" : "audio/m4a",
        },
        language: settings.language,
      },
      { primary: provider },
    );
    text = result.text;
  }

  // Voice Commands: checked on the raw transcript, before any processing —
  // see spec/commands-contract.md for why. A match skips cleanup/capture/
  // translation entirely; the caller executes the command instead.
  if (settings.commandsEnabled) {
    const command = matchVoiceCommand(text);
    if (command) {
      return { text, captured: [], command };
    }
  }

  const llm = makeLlm(settings);
  if (settings.llmCleanup && llm) onStatus?.("Polishing with LLM…");
  text = await postProcess(text, { llm: settings.llmCleanup ? llm : undefined });

  // Capture Engine: transcript → structured intents for the AI Inbox.
  // Runs on the original-language text — translation (below) never affects
  // what gets captured, so Inbox items keep the speaker's language.
  let captured: CapturedItem[] = [];
  if (settings.captureEnabled && llm) {
    onStatus?.("Extracting tasks & ideas…");
    try {
      captured = await extractIntents(text, llm);
    } catch {
      // Capture is best-effort; the dictation result must never be lost to it.
    }
  }

  // Instant Translation: best-effort — a failed call just omits translatedText.
  let translatedText: string | undefined;
  if (settings.translateEnabled && llm) {
    onStatus?.(`Translating to ${settings.translateTargetLanguage}…`);
    try {
      translatedText = await llm.translate(text, settings.translateTargetLanguage);
    } catch {
      // Fall back to showing only the original text.
    }
  }

  return { text, captured, translatedText };
}
