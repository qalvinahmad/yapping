/**
 * Settings persisted in localStorage. BYOK: keys stay in this browser only
 * and are sent exclusively to the provider the user selected.
 */

export type ProviderChoice =
  | "local-browser"
  | "groq"
  | "openai"
  | "local-server"
  | "deepgram"
  | "elevenlabs"
  | "openrouter";

export interface Settings {
  provider: ProviderChoice;
  language: string; // "auto" or ISO code
  groqApiKey: string;
  openaiApiKey: string;
  deepgramApiKey: string;
  elevenlabsApiKey: string;
  openrouterApiKey: string;
  localServerUrl: string;
  llmCleanup: boolean;
  /** Capture Engine: extract tasks/ideas/notes into the AI Inbox. */
  captureEnabled: boolean;
  /** Optional OpenAI-compatible chat endpoint for LLM steps (e.g. Ollama). Empty = OpenRouter. */
  llmBaseUrl: string;
  /** Memory Engine: embed captured items and auto-link related ones. */
  memoryEnabled: boolean;
  /** Instant Translation: translate the cleaned result into targetLanguage. */
  translateEnabled: boolean;
  /** Human-readable language name — substituted into the translate prompt directly. */
  translateTargetLanguage: string;
  /**
   * Voice Commands: interpret phrases starting with tambah/cari/ringkas
   * (or add/search/summarize) as commands instead of dictation. Opt-in —
   * see spec/commands-contract.md for why this defaults to off.
   */
  commandsEnabled: boolean;
}

/** Target languages for Instant Translation. No "auto" — a translation needs a specific target. */
export const TRANSLATE_LANGUAGES = [
  "English",
  "Indonesian",
  "Japanese",
  "Korean",
  "Chinese",
  "Spanish",
  "French",
  "German",
] as const;

export const DEFAULT_SETTINGS: Settings = {
  provider: "local-browser",
  language: "auto",
  groqApiKey: "",
  openaiApiKey: "",
  deepgramApiKey: "",
  elevenlabsApiKey: "",
  openrouterApiKey: "",
  localServerUrl: "http://127.0.0.1:8080/v1",
  llmCleanup: false,
  captureEnabled: false,
  llmBaseUrl: "",
  memoryEnabled: false,
  translateEnabled: false,
  translateTargetLanguage: "English",
  commandsEnabled: false,
};

const STORAGE_KEY = "yapping.settings.v1";

export function loadSettings(): Settings {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (!raw) return DEFAULT_SETTINGS;
    return { ...DEFAULT_SETTINGS, ...(JSON.parse(raw) as Partial<Settings>) };
  } catch {
    return DEFAULT_SETTINGS;
  }
}

export function saveSettings(settings: Settings): void {
  localStorage.setItem(STORAGE_KEY, JSON.stringify(settings));
}

export const PROVIDER_LABELS: Record<ProviderChoice, string> = {
  "local-browser": "Local (in-browser Whisper)",
  groq: "Groq (Whisper)",
  openai: "OpenAI",
  "local-server": "Local server (whisper.cpp)",
  deepgram: "Deepgram",
  elevenlabs: "ElevenLabs",
  openrouter: "OpenRouter (audio chat model)",
};
