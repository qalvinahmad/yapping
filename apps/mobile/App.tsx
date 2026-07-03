import AsyncStorage from "@react-native-async-storage/async-storage";
import * as Clipboard from "expo-clipboard";
import {
  IOSOutputFormat,
  RecordingPresets,
  requestRecordingPermissionsAsync,
  useAudioRecorder,
  type RecordingOptions,
} from "expo-audio";
import { StatusBar } from "expo-status-bar";
import { useEffect, useState } from "react";
import {
  FlatList,
  Modal,
  Pressable,
  ScrollView,
  StyleSheet,
  Switch,
  Text,
  TextInput,
  View,
} from "react-native";

import {
  DEFAULT_SETTINGS,
  loadHistory,
  loadSettings,
  PROVIDER_LABELS,
  saveHistory,
  saveSettings,
  type HistoryItem,
  type ProviderChoice,
  type Settings,
} from "./src/settings";
import { localUnavailableReason, missingKey, transcribeUri } from "./src/transcribe";

type Phase = "idle" | "recording" | "processing";

/** whisper.rn consumes WAV; expo-audio can record LINEARPCM wav on iOS. */
const WAV_OVERRIDES: Partial<RecordingOptions> = {
  extension: ".wav",
  sampleRate: 16000,
  numberOfChannels: 1,
  ios: {
    ...RecordingPresets.HIGH_QUALITY!.ios,
    outputFormat: IOSOutputFormat.LINEARPCM,
    linearPCMBitDepth: 16,
    linearPCMIsFloat: false,
    linearPCMIsBigEndian: false,
  },
};

const ACCENT = "#5A5FCF";
const INK = "#24252D";
const INK_SOFT = "#6B6D7A";
const BG = "#F4F4F6";
const SURFACE = "#FFFFFF";
const DANGER = "#C25252";

export default function App() {
  const recorder = useAudioRecorder(RecordingPresets.HIGH_QUALITY);
  const [settings, setSettings] = useState<Settings>(DEFAULT_SETTINGS);
  const [history, setHistory] = useState<HistoryItem[]>([]);
  const [phase, setPhase] = useState<Phase>("idle");
  const [status, setStatus] = useState("Tap to dictate");
  const [error, setError] = useState("");
  const [result, setResult] = useState("");
  const [showSettings, setShowSettings] = useState(false);

  useEffect(() => {
    void (async () => {
      setSettings(await loadSettings());
      setHistory(await loadHistory());
    })();
  }, []);

  const updateSettings = (patch: Partial<Settings>) => {
    setSettings((prev) => {
      const next = { ...prev, ...patch };
      void saveSettings(next);
      return next;
    });
  };

  const start = async () => {
    setError("");
    setResult("");
    const { granted } = await requestRecordingPermissionsAsync();
    if (!granted) {
      setError("Microphone permission denied");
      return;
    }
    await recorder.prepareToRecordAsync(
      settings.provider === "local" ? WAV_OVERRIDES : undefined,
    );
    recorder.record();
    setPhase("recording");
    setStatus("Recording — tap to finish");
  };

  const stopAndTranscribe = async () => {
    setPhase("processing");
    setStatus("Transcribing…");
    try {
      await recorder.stop();
      const uri = recorder.uri;
      if (!uri) throw new Error("No recording produced");
      const text = await transcribeUri(uri, settings, setStatus);
      setResult(text);
      await Clipboard.setStringAsync(text);
      setStatus("Copied to clipboard");
      const next = [
        {
          id: `${Date.now()}`,
          text,
          provider: settings.provider,
          createdAt: new Date().toISOString(),
        },
        ...history,
      ].slice(0, 100);
      setHistory(next);
      await saveHistory(next);
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
      setStatus("Tap to dictate");
    } finally {
      setPhase("idle");
    }
  };

  const clearHistory = async () => {
    setHistory([]);
    await AsyncStorage.removeItem("yapping.history.v1");
  };

  const keyMissing = missingKey(settings);
  const localReason = localUnavailableReason(settings);

  return (
    <View style={styles.container}>
      <StatusBar style="dark" />
      <View style={styles.header}>
        <View style={styles.brand}>
          <View style={styles.brandDot} />
          <Text style={styles.title}>Yapping</Text>
        </View>
        <Pressable style={styles.ghostButton} onPress={() => setShowSettings(true)}>
          <Text style={styles.ghostButtonText}>Settings</Text>
        </Pressable>
      </View>

      <View style={styles.main}>
        <Pressable
          style={[
            styles.recordButton,
            phase === "recording" && styles.recording,
            (phase === "processing" || keyMissing || localReason !== null) &&
              styles.disabled,
          ]}
          disabled={phase === "processing" || keyMissing || localReason !== null}
          onPress={phase === "recording" ? stopAndTranscribe : start}
        >
          <View style={phase === "recording" ? styles.stopShape : styles.micShape} />
        </Pressable>
        <Text style={styles.statusText}>
          {localReason ??
            (keyMissing
              ? `Add a ${PROVIDER_LABELS[settings.provider]} key in Settings`
              : status)}
        </Text>
        {error ? <Text style={styles.errorText}>{error}</Text> : null}
        {result ? (
          <View style={styles.card}>
            <Text style={styles.resultText}>{result}</Text>
            <Pressable
              style={styles.ghostButton}
              onPress={() => Clipboard.setStringAsync(result)}
            >
              <Text style={styles.ghostButtonText}>Copy</Text>
            </Pressable>
          </View>
        ) : null}
      </View>

      {history.length > 0 && (
        <View style={styles.historySection}>
          <View style={styles.historyHeader}>
            <Text style={styles.historyTitle}>HISTORY</Text>
            <Pressable onPress={clearHistory}>
              <Text style={styles.clearText}>Clear</Text>
            </Pressable>
          </View>
          <FlatList
            data={history}
            keyExtractor={(item) => item.id}
            renderItem={({ item }) => (
              <Pressable
                style={styles.card}
                onPress={() => Clipboard.setStringAsync(item.text)}
              >
                <Text numberOfLines={3} style={styles.resultText}>
                  {item.text}
                </Text>
                <Text style={styles.historyMeta}>
                  {new Date(item.createdAt).toLocaleString()} · {item.provider}
                </Text>
              </Pressable>
            )}
          />
        </View>
      )}

      <Modal visible={showSettings} animationType="slide" transparent>
        <View style={styles.modalBackdrop}>
          <View style={styles.modalSheet}>
            <ScrollView>
              <Text style={styles.modalTitle}>Settings</Text>

              <Text style={styles.fieldLabel}>Provider</Text>
              <View style={styles.providerRow}>
                {(Object.keys(PROVIDER_LABELS) as ProviderChoice[]).map((id) => (
                  <Pressable
                    key={id}
                    style={[
                      styles.providerChip,
                      settings.provider === id && styles.providerChipActive,
                    ]}
                    onPress={() => updateSettings({ provider: id })}
                  >
                    <Text
                      style={[
                        styles.providerChipText,
                        settings.provider === id && styles.providerChipTextActive,
                      ]}
                    >
                      {PROVIDER_LABELS[id]}
                    </Text>
                  </Pressable>
                ))}
              </View>

              <Text style={styles.fieldLabel}>Language (auto / id / en / …)</Text>
              <TextInput
                style={styles.input}
                value={settings.language}
                autoCapitalize="none"
                onChangeText={(language) => updateSettings({ language })}
              />

              {settings.provider === "groq" && (
                <KeyField
                  label="Groq API key"
                  value={settings.groqApiKey}
                  onChange={(groqApiKey) => updateSettings({ groqApiKey })}
                />
              )}
              {settings.provider === "openai" && (
                <KeyField
                  label="OpenAI API key"
                  value={settings.openaiApiKey}
                  onChange={(openaiApiKey) => updateSettings({ openaiApiKey })}
                />
              )}
              {settings.provider === "deepgram" && (
                <KeyField
                  label="Deepgram API key"
                  value={settings.deepgramApiKey}
                  onChange={(deepgramApiKey) => updateSettings({ deepgramApiKey })}
                />
              )}
              {settings.provider === "elevenlabs" && (
                <KeyField
                  label="ElevenLabs API key"
                  value={settings.elevenlabsApiKey}
                  onChange={(elevenlabsApiKey) => updateSettings({ elevenlabsApiKey })}
                />
              )}
              {(settings.provider === "openrouter" || settings.llmCleanup) && (
                <KeyField
                  label="OpenRouter API key"
                  value={settings.openrouterApiKey}
                  onChange={(openrouterApiKey) => updateSettings({ openrouterApiKey })}
                />
              )}

              <View style={styles.switchRow}>
                <Text style={styles.switchLabel}>LLM cleanup (OpenRouter)</Text>
                <Switch
                  value={settings.llmCleanup}
                  onValueChange={(llmCleanup) => updateSettings({ llmCleanup })}
                />
              </View>

              <Text style={styles.hint}>
                Keys are stored only on this device and sent only to the provider you
                pick.
              </Text>

              <Pressable
                style={styles.saveButton}
                onPress={() => setShowSettings(false)}
              >
                <Text style={styles.saveButtonText}>Done</Text>
              </Pressable>
            </ScrollView>
          </View>
        </View>
      </Modal>
    </View>
  );
}

function KeyField({
  label,
  value,
  onChange,
}: {
  label: string;
  value: string;
  onChange: (value: string) => void;
}) {
  return (
    <View>
      <Text style={styles.fieldLabel}>{label}</Text>
      <TextInput
        style={styles.input}
        value={value}
        onChangeText={onChange}
        secureTextEntry
        autoCapitalize="none"
        autoCorrect={false}
      />
    </View>
  );
}

const styles = StyleSheet.create({
  container: { flex: 1, backgroundColor: BG, paddingTop: 64, paddingHorizontal: 20 },
  header: {
    flexDirection: "row",
    justifyContent: "space-between",
    alignItems: "center",
    marginBottom: 28,
  },
  brand: { flexDirection: "row", alignItems: "center", gap: 10 },
  brandDot: { width: 12, height: 12, borderRadius: 6, backgroundColor: ACCENT },
  title: { fontSize: 20, fontWeight: "600", color: INK },
  main: { alignItems: "center", gap: 14 },
  recordButton: {
    width: 96,
    height: 96,
    borderRadius: 48,
    backgroundColor: ACCENT,
    alignItems: "center",
    justifyContent: "center",
    shadowColor: "#1E202C",
    shadowOpacity: 0.15,
    shadowRadius: 12,
    shadowOffset: { width: 0, height: 6 },
    elevation: 6,
  },
  recording: { backgroundColor: DANGER },
  disabled: { opacity: 0.45 },
  micShape: {
    width: 22,
    height: 34,
    borderRadius: 11,
    borderWidth: 3,
    borderColor: "#FFFFFF",
  },
  stopShape: { width: 26, height: 26, borderRadius: 5, backgroundColor: "#FFFFFF" },
  statusText: { color: INK_SOFT, fontSize: 14, textAlign: "center" },
  errorText: { color: DANGER, fontSize: 13, textAlign: "center" },
  card: {
    backgroundColor: SURFACE,
    borderRadius: 14,
    padding: 16,
    marginTop: 12,
    width: "100%",
    gap: 10,
    shadowColor: "#1E202C",
    shadowOpacity: 0.08,
    shadowRadius: 10,
    shadowOffset: { width: 0, height: 3 },
    elevation: 3,
  },
  resultText: { color: INK, fontSize: 14, lineHeight: 20 },
  ghostButton: {
    backgroundColor: "#ECEDFB",
    borderRadius: 10,
    paddingVertical: 7,
    paddingHorizontal: 12,
    alignSelf: "flex-start",
  },
  ghostButtonText: { color: ACCENT, fontSize: 13, fontWeight: "600" },
  historySection: { flex: 1, marginTop: 28 },
  historyHeader: {
    flexDirection: "row",
    justifyContent: "space-between",
    alignItems: "center",
    marginBottom: 6,
  },
  historyTitle: { color: INK_SOFT, fontSize: 12, letterSpacing: 1.2, fontWeight: "600" },
  clearText: { color: DANGER, fontSize: 13, fontWeight: "600" },
  historyMeta: { color: INK_SOFT, fontSize: 12 },
  modalBackdrop: {
    flex: 1,
    backgroundColor: "rgba(20, 21, 28, 0.45)",
    justifyContent: "flex-end",
  },
  modalSheet: {
    backgroundColor: SURFACE,
    borderTopLeftRadius: 20,
    borderTopRightRadius: 20,
    padding: 20,
    maxHeight: "85%",
  },
  modalTitle: { fontSize: 18, fontWeight: "600", color: INK, marginBottom: 14 },
  fieldLabel: {
    color: INK_SOFT,
    fontSize: 13,
    fontWeight: "600",
    marginTop: 12,
    marginBottom: 6,
  },
  providerRow: { flexDirection: "row", flexWrap: "wrap", gap: 8 },
  providerChip: {
    borderRadius: 10,
    paddingVertical: 8,
    paddingHorizontal: 12,
    backgroundColor: BG,
  },
  providerChipActive: { backgroundColor: ACCENT },
  providerChipText: { color: INK_SOFT, fontSize: 13, fontWeight: "500" },
  providerChipTextActive: { color: "#FFFFFF" },
  input: {
    borderRadius: 10,
    borderWidth: 1,
    borderColor: "#D8D9E0",
    backgroundColor: BG,
    paddingVertical: 9,
    paddingHorizontal: 12,
    fontSize: 14,
    color: INK,
  },
  switchRow: {
    flexDirection: "row",
    justifyContent: "space-between",
    alignItems: "center",
    marginTop: 16,
  },
  switchLabel: { color: INK, fontSize: 14 },
  hint: { color: INK_SOFT, fontSize: 12, marginTop: 12 },
  saveButton: {
    backgroundColor: ACCENT,
    borderRadius: 12,
    paddingVertical: 12,
    alignItems: "center",
    marginTop: 18,
    marginBottom: 8,
  },
  saveButtonText: { color: "#FFFFFF", fontSize: 15, fontWeight: "600" },
});
