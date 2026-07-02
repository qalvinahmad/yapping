import AsyncStorage from "@react-native-async-storage/async-storage";

/**
 * Settings persisted in AsyncStorage. BYOK: keys stay on this device only
 * and are sent exclusively to the provider the user selected.
 * TODO(v0.2): move keys to expo-secure-store.
 */

export type ProviderChoice =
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
}

export const DEFAULT_SETTINGS: Settings = {
  provider: "groq",
  language: "auto",
  groqApiKey: "",
  openaiApiKey: "",
  deepgramApiKey: "",
  elevenlabsApiKey: "",
  openrouterApiKey: "",
  llmCleanup: false,
};

export const PROVIDER_LABELS: Record<ProviderChoice, string> = {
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

export async function loadSettings(): Promise<Settings> {
  try {
    const raw = await AsyncStorage.getItem(SETTINGS_KEY);
    if (!raw) return DEFAULT_SETTINGS;
    return { ...DEFAULT_SETTINGS, ...(JSON.parse(raw) as Partial<Settings>) };
  } catch {
    return DEFAULT_SETTINGS;
  }
}

export async function saveSettings(settings: Settings): Promise<void> {
  await AsyncStorage.setItem(SETTINGS_KEY, JSON.stringify(settings));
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
