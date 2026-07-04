import AsyncStorage from "@react-native-async-storage/async-storage";
import * as SecureStore from "expo-secure-store";

/**
 * Non-secret settings live in AsyncStorage; API keys live in expo-secure-store
 * (iOS Keychain / Android Keystore-backed). BYOK: keys stay on this device
 * only and are sent exclusively to the provider the user selected.
 */

export type ProviderChoice =
  | "local"
  | "groq"
  | "openai"
  | "deepgram"
  | "elevenlabs"
  | "openrouter";

export interface Settings {
  provider: ProviderChoice;
  language: string;
  groqApiKey: string;
  openaiApiKey: string;
  deepgramApiKey: string;
  elevenlabsApiKey: string;
  openrouterApiKey: string;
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
  provider: "groq",
  language: "auto",
  groqApiKey: "",
  openaiApiKey: "",
  deepgramApiKey: "",
  elevenlabsApiKey: "",
  openrouterApiKey: "",
  llmCleanup: false,
  captureEnabled: false,
  llmBaseUrl: "",
  memoryEnabled: false,
  translateEnabled: false,
  translateTargetLanguage: "English",
  commandsEnabled: false,
};

export const PROVIDER_LABELS: Record<ProviderChoice, string> = {
  local: "Local (on-device, iOS dev build)",
  groq: "Groq (Whisper)",
  openai: "OpenAI",
  deepgram: "Deepgram",
  elevenlabs: "ElevenLabs",
  openrouter: "OpenRouter",
};

export interface HistoryItem {
  id: string;
  text: string;
  provider: string;
  createdAt: string;
}

const SETTINGS_KEY = "yapping.settings.v1";
const HISTORY_KEY = "yapping.history.v1";

const SECURE_KEYS: Record<string, keyof Settings> = {
  "yapping.key.groq": "groqApiKey",
  "yapping.key.openai": "openaiApiKey",
  "yapping.key.deepgram": "deepgramApiKey",
  "yapping.key.elevenlabs": "elevenlabsApiKey",
  "yapping.key.openrouter": "openrouterApiKey",
};

async function readSecure(key: string): Promise<string> {
  try {
    return (await SecureStore.getItemAsync(key)) ?? "";
  } catch {
    return "";
  }
}

async function writeSecure(key: string, value: string): Promise<void> {
  try {
    if (value) {
      await SecureStore.setItemAsync(key, value);
    } else {
      await SecureStore.deleteItemAsync(key);
    }
  } catch {
    // Keep the in-memory value usable even when persistence fails.
  }
}

export async function loadSettings(): Promise<Settings> {
  let json: Partial<Settings> = {};
  try {
    const raw = await AsyncStorage.getItem(SETTINGS_KEY);
    if (raw) json = JSON.parse(raw) as Partial<Settings>;
  } catch {
    // fall through to defaults
  }

  // One-time migration: v0.1 stored keys inside the AsyncStorage JSON.
  let migrated = false;
  for (const [secureKey, field] of Object.entries(SECURE_KEYS)) {
    const legacy = json[field];
    if (typeof legacy === "string" && legacy.length > 0) {
      await writeSecure(secureKey, legacy);
      migrated = true;
    }
    delete json[field];
  }
  if (migrated) {
    await AsyncStorage.setItem(SETTINGS_KEY, JSON.stringify(json));
  }

  const settings: Settings = { ...DEFAULT_SETTINGS, ...json };
  for (const [secureKey, field] of Object.entries(SECURE_KEYS)) {
    (settings[field] as string) = await readSecure(secureKey);
  }
  return settings;
}

export async function saveSettings(settings: Settings): Promise<void> {
  for (const [secureKey, field] of Object.entries(SECURE_KEYS)) {
    await writeSecure(secureKey, settings[field] as string);
  }
  const { groqApiKey, openaiApiKey, deepgramApiKey, elevenlabsApiKey, openrouterApiKey, ...rest } =
    settings;
  await AsyncStorage.setItem(SETTINGS_KEY, JSON.stringify(rest));
}

export async function loadHistory(): Promise<HistoryItem[]> {
  try {
    return JSON.parse((await AsyncStorage.getItem(HISTORY_KEY)) ?? "[]") as HistoryItem[];
  } catch {
    return [];
  }
}

export async function saveHistory(history: HistoryItem[]): Promise<void> {
  await AsyncStorage.setItem(HISTORY_KEY, JSON.stringify(history.slice(0, 100)));
}
