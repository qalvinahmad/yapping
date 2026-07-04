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
  Linking,
  Modal,
  Pressable,
  ScrollView,
  StyleSheet,
  Switch,
  Text,
  TextInput,
  View,
} from "react-native";

import type { CapturedItem, CapturedKind, VoiceCommand } from "@yapping/core";

import { openGoogleCalendar, openMailto, resolveAction } from "./src/actions";
import {
  clearInbox,
  deleteInboxItem,
  loadInboxItems,
  relatedTitles,
  saveInboxItem,
  type InboxItem,
  type RelatedDisplay,
} from "./src/db";
import { addCapturedItems } from "./src/memoryEngine";
import {
  DEFAULT_SETTINGS,
  loadHistory,
  loadSettings,
  PROVIDER_LABELS,
  saveHistory,
  saveSettings,
  TRANSLATE_LANGUAGES,
  type HistoryItem,
  type ProviderChoice,
  type Settings,
} from "./src/settings";
import { localUnavailableReason, makeLlm, missingKey, transcribeUri } from "./src/transcribe";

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

const KIND_COLORS: Record<CapturedKind, string> = {
  task: "#2E7D43",
  idea: "#A06B1F",
  reminder: "#B04A4A",
  journal: "#6A4FB3",
  note: ACCENT,
  question: "#2E7391",
  shopping: "#A83E77",
  event: "#3565A8",
};

export default function App() {
  const recorder = useAudioRecorder(RecordingPresets.HIGH_QUALITY);
  const [settings, setSettings] = useState<Settings>(DEFAULT_SETTINGS);
  const [history, setHistory] = useState<HistoryItem[]>([]);
  const [inbox, setInbox] = useState<InboxItem[]>([]);
  const [related, setRelated] = useState<Record<string, RelatedDisplay[]>>({});
  const [phase, setPhase] = useState<Phase>("idle");
  const [status, setStatus] = useState("Tap to dictate");
  const [error, setError] = useState("");
  const [permissionBlocked, setPermissionBlocked] = useState(false);
  const [result, setResult] = useState("");
  const [translatedResult, setTranslatedResult] = useState("");
  const [showSettings, setShowSettings] = useState(false);
  const [searchQuery, setSearchQuery] = useState<string | null>(null);
  const [summaryText, setSummaryText] = useState<string | null>(null);

  useEffect(() => {
    void (async () => {
      setSettings(await loadSettings());
      setHistory(await loadHistory());
      setInbox(await loadInboxItems());
    })();
  }, []);

  useEffect(() => {
    if (inbox.length === 0) {
      setRelated({});
      return;
    }
    void (async () => {
      const entries = await Promise.all(
        inbox.map(async (item) => [item.id, await relatedTitles(item.id)] as const),
      );
      setRelated(Object.fromEntries(entries));
    })();
  }, [inbox.length]);

  const updateSettings = (patch: Partial<Settings>) => {
    setSettings((prev) => {
      const next = { ...prev, ...patch };
      void saveSettings(next);
      return next;
    });
  };

  const start = async () => {
    setError("");
    setPermissionBlocked(false);
    setResult("");
    setTranslatedResult("");
    const { granted, canAskAgain } = await requestRecordingPermissionsAsync();
    if (!granted) {
      setError(
        canAskAgain
          ? "Microphone permission denied"
          : "Microphone permission denied — enable it in Settings to record.",
      );
      setPermissionBlocked(!canAskAgain);
      return;
    }
    await recorder.prepareToRecordAsync(
      settings.provider === "local" ? WAV_OVERRIDES : undefined,
    );
    recorder.record();
    setPhase("recording");
    setStatus("Recording — tap to finish");
  };

  /** Executes a matched Voice Command; returns the status text to show. */
  const runVoiceCommand = async (command: VoiceCommand): Promise<string> => {
    switch (command.type) {
      case "add_task": {
        const item: CapturedItem = { kind: "task", title: command.title, tags: [] };
        const saved = await addCapturedItems([item], settings);
        setInbox((prev) => [...saved, ...prev]);
        return `Task added: ${command.title}`;
      }
      case "search": {
        const query = command.query.toLowerCase();
        const count = inbox.filter(
          (item) =>
            item.title.toLowerCase().includes(query) ||
            (item.details ?? "").toLowerCase().includes(query),
        ).length;
        setSearchQuery(command.query);
        setSummaryText(null);
        return `${count} result(s) for "${command.query}"`;
      }
      case "summarize": {
        const llm = makeLlm(settings);
        if (!llm) return "Add an OpenRouter key or LLM endpoint to summarize";
        const recent = history
          .slice(0, 5)
          .map((h) => h.text)
          .join("\n\n");
        if (!recent) return "No recent dictations to summarize";
        try {
          const summary = await llm.summarize(recent);
          setSummaryText(summary);
          setSearchQuery(null);
          return "Summary ready";
        } catch (e) {
          return `Summarize failed: ${e instanceof Error ? e.message : String(e)}`;
        }
      }
    }
  };

  const stopAndTranscribe = async () => {
    setPhase("processing");
    setStatus("Transcribing…");
    try {
      await recorder.stop();
      const uri = recorder.uri;
      if (!uri) throw new Error("No recording produced");
      const outcome = await transcribeUri(uri, settings, setStatus);

      // Voice Commands: execute instead of showing a normal dictation result.
      if (outcome.command) {
        setResult("");
        setTranslatedResult("");
        setStatus(await runVoiceCommand(outcome.command));
        return;
      }

      setResult(outcome.text);
      setTranslatedResult(outcome.translatedText ?? "");
      // Instant Translation: the translated text is the useful paste target.
      await Clipboard.setStringAsync(outcome.translatedText ?? outcome.text);
      const next = [
        {
          id: `${Date.now()}`,
          text: outcome.text,
          provider: settings.provider,
          createdAt: new Date().toISOString(),
        },
        ...history,
      ].slice(0, 100);
      setHistory(next);
      await saveHistory(next);
      if (outcome.captured.length > 0) {
        if (settings.memoryEnabled) setStatus("Linking related items…");
        const saved = await addCapturedItems(outcome.captured, settings);
        setInbox((prev) => [...saved, ...prev]);
        setStatus(`Copied — ${outcome.captured.length} item(s) captured to Inbox`);
      } else {
        setStatus("Copied to clipboard");
      }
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

  const toggleDone = async (item: InboxItem) => {
    const updated = { ...item, done: !item.done };
    await saveInboxItem(updated);
    setInbox((prev) => prev.map((entry) => (entry.id === item.id ? updated : entry)));
  };

  const deleteItem = async (id: string) => {
    await deleteInboxItem(id);
    setInbox((prev) => prev.filter((entry) => entry.id !== id));
  };

  const clearAllInbox = async () => {
    await clearInbox();
    setInbox([]);
    setRelated({});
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

      <ScrollView
        style={styles.scroll}
        contentContainerStyle={styles.scrollContent}
      >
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
          {permissionBlocked ? (
            <Pressable style={styles.ghostButton} onPress={() => Linking.openSettings()}>
              <Text style={styles.ghostButtonText}>Open Settings</Text>
            </Pressable>
          ) : null}
          {result ? (
            <View style={styles.card}>
              <Text style={styles.resultText}>{translatedResult || result}</Text>
              {translatedResult ? (
                <Text style={styles.translationOriginal}>Original: {result}</Text>
              ) : null}
              <Pressable
                style={styles.ghostButton}
                onPress={() => Clipboard.setStringAsync(translatedResult || result)}
              >
                <Text style={styles.ghostButtonText}>Copy</Text>
              </Pressable>
            </View>
          ) : null}
          {summaryText ? (
            <View style={styles.card}>
              <Text style={styles.resultText}>{summaryText}</Text>
              <Pressable style={styles.ghostButton} onPress={() => setSummaryText(null)}>
                <Text style={styles.ghostButtonText}>Dismiss</Text>
              </Pressable>
            </View>
          ) : null}
        </View>

        {inbox.length > 0 && (
          <View style={styles.historySection}>
            <View style={styles.historyHeader}>
              <Text style={styles.historyTitle}>
                {searchQuery ? `SEARCH: "${searchQuery}"` : "AI INBOX"}
              </Text>
              {searchQuery ? (
                <Pressable onPress={() => setSearchQuery(null)}>
                  <Text style={styles.clearText}>Clear search</Text>
                </Pressable>
              ) : (
                <Pressable onPress={clearAllInbox}>
                  <Text style={styles.clearText}>Clear</Text>
                </Pressable>
              )}
            </View>
            {inbox
              .filter((item) => {
                if (!searchQuery) return true;
                const query = searchQuery.toLowerCase();
                return (
                  item.title.toLowerCase().includes(query) ||
                  (item.details ?? "").toLowerCase().includes(query)
                );
              })
              .map((item) => {
              const action = resolveAction(item);
              const itemRelated = related[item.id] ?? [];
              return (
                <View key={item.id} style={[styles.card, styles.inboxCard]}>
                  <Pressable
                    style={[styles.checkBox, item.done && styles.checkBoxDone]}
                    onPress={() => toggleDone(item)}
                  >
                    {item.done ? <Text style={styles.checkMark}>✓</Text> : null}
                  </Pressable>
                  <View style={styles.inboxBody}>
                    <Text
                      style={[styles.inboxTitle, item.done && styles.inboxTitleDone]}
                    >
                      {item.title}
                    </Text>
                    {item.details ? (
                      <Text style={styles.historyMeta}>{item.details}</Text>
                    ) : null}
                    <View style={styles.metaRow}>
                      <View
                        style={[
                          styles.kindChip,
                          { backgroundColor: `${KIND_COLORS[item.kind]}22` },
                        ]}
                      >
                        <Text style={[styles.kindChipText, { color: KIND_COLORS[item.kind] }]}>
                          {item.kind}
                        </Text>
                      </View>
                      {[
                        item.due ? `due: ${item.due}` : null,
                        item.person,
                        item.project,
                        item.priority,
                        item.mood ? `mood: ${item.mood}` : null,
                        ...item.tags,
                      ]
                        .filter((m): m is string => Boolean(m))
                        .map((m) => (
                          <Text key={m} style={styles.historyMeta}>
                            {m}
                          </Text>
                        ))}
                    </View>
                    {(action || item.person) && (
                      <View style={styles.actionRow}>
                        {action?.kind === "reminder" && (
                          <Pressable
                            style={styles.actionChip}
                            onPress={() => openGoogleCalendar(action, item.details)}
                          >
                            <Text style={styles.actionChipText}>Add reminder</Text>
                          </Pressable>
                        )}
                        {action?.kind === "calendar" && (
                          <Pressable
                            style={styles.actionChip}
                            onPress={() => openGoogleCalendar(action, item.details)}
                          >
                            <Text style={styles.actionChipText}>Add to calendar</Text>
                          </Pressable>
                        )}
                        {item.person && (
                          <Pressable
                            style={styles.actionChip}
                            onPress={() => openMailto(item)}
                          >
                            <Text style={styles.actionChipText}>Email</Text>
                          </Pressable>
                        )}
                      </View>
                    )}
                    {itemRelated.length > 0 && (
                      <Text style={styles.relatedText}>
                        Related: {itemRelated.map((r) => r.title).join(", ")}
                      </Text>
                    )}
                  </View>
                  <Pressable onPress={() => deleteItem(item.id)}>
                    <Text style={styles.clearText}>×</Text>
                  </Pressable>
                </View>
              );
            })}
          </View>
        )}

        {history.length > 0 && (
          <View style={styles.historySection}>
            <View style={styles.historyHeader}>
              <Text style={styles.historyTitle}>HISTORY</Text>
              <Pressable onPress={clearHistory}>
                <Text style={styles.clearText}>Clear</Text>
              </Pressable>
            </View>
            {history.map((item) => (
              <Pressable
                key={item.id}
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
            ))}
          </View>
        )}
      </ScrollView>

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
              {(settings.provider === "openrouter" ||
                settings.llmCleanup ||
                settings.captureEnabled ||
                settings.translateEnabled) && (
                <KeyField
                  label="OpenRouter API key"
                  value={settings.openrouterApiKey}
                  onChange={(openrouterApiKey) => updateSettings({ openrouterApiKey })}
                />
              )}

              <View style={styles.switchRow}>
                <Text style={styles.switchLabel}>LLM cleanup</Text>
                <Switch
                  value={settings.llmCleanup}
                  onValueChange={(llmCleanup) => updateSettings({ llmCleanup })}
                />
              </View>

              <View style={styles.switchRow}>
                <Text style={styles.switchLabel}>AI Capture (tasks & ideas → Inbox)</Text>
                <Switch
                  value={settings.captureEnabled}
                  onValueChange={(captureEnabled) => updateSettings({ captureEnabled })}
                />
              </View>

              {(settings.llmCleanup || settings.captureEnabled || settings.translateEnabled) && (
                <View>
                  <Text style={styles.fieldLabel}>
                    LLM endpoint (optional, e.g. Ollama — empty = OpenRouter)
                  </Text>
                  <TextInput
                    style={styles.input}
                    value={settings.llmBaseUrl}
                    onChangeText={(llmBaseUrl) => updateSettings({ llmBaseUrl })}
                    placeholder="http://192.168.1.10:11434/v1"
                    autoCapitalize="none"
                    autoCorrect={false}
                  />
                </View>
              )}

              <View style={styles.switchRow}>
                <Text style={styles.switchLabel}>Instant Translation</Text>
                <Switch
                  value={settings.translateEnabled}
                  onValueChange={(translateEnabled) => updateSettings({ translateEnabled })}
                />
              </View>

              {settings.translateEnabled && (
                <View>
                  <Text style={styles.fieldLabel}>Translate to</Text>
                  <View style={styles.providerRow}>
                    {TRANSLATE_LANGUAGES.map((lang) => (
                      <Pressable
                        key={lang}
                        style={[
                          styles.providerChip,
                          settings.translateTargetLanguage === lang &&
                            styles.providerChipActive,
                        ]}
                        onPress={() => updateSettings({ translateTargetLanguage: lang })}
                      >
                        <Text
                          style={[
                            styles.providerChipText,
                            settings.translateTargetLanguage === lang &&
                              styles.providerChipTextActive,
                          ]}
                        >
                          {lang}
                        </Text>
                      </Pressable>
                    ))}
                  </View>
                </View>
              )}

              <View style={styles.switchRow}>
                <Text style={styles.switchLabel}>Memory Engine (embed & auto-link)</Text>
                <Switch
                  value={settings.memoryEnabled}
                  onValueChange={(memoryEnabled) => updateSettings({ memoryEnabled })}
                />
              </View>

              {settings.memoryEnabled &&
                !settings.llmBaseUrl &&
                settings.provider !== "openai" && (
                  <KeyField
                    label="OpenAI API key (embeddings fallback)"
                    value={settings.openaiApiKey}
                    onChange={(openaiApiKey) => updateSettings({ openaiApiKey })}
                  />
                )}

              <View style={styles.switchRow}>
                <Text style={styles.switchLabel}>Voice Commands</Text>
                <Switch
                  value={settings.commandsEnabled}
                  onValueChange={(commandsEnabled) => updateSettings({ commandsEnabled })}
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
  scroll: { flex: 1 },
  scrollContent: { paddingBottom: 40 },
  inboxCard: { flexDirection: "row", alignItems: "flex-start", gap: 10 },
  inboxBody: { flex: 1, gap: 4 },
  inboxTitle: { color: INK, fontSize: 14, fontWeight: "600" },
  inboxTitleDone: { textDecorationLine: "line-through", color: INK_SOFT },
  metaRow: {
    flexDirection: "row",
    flexWrap: "wrap",
    alignItems: "center",
    gap: 8,
    marginTop: 2,
  },
  kindChip: {
    borderRadius: 6,
    paddingHorizontal: 8,
    paddingVertical: 2,
  },
  kindChipText: { fontSize: 12, fontWeight: "600" },
  actionRow: {
    flexDirection: "row",
    flexWrap: "wrap",
    gap: 6,
    marginTop: 6,
  },
  actionChip: {
    backgroundColor: "#ECEDFB",
    borderRadius: 8,
    paddingVertical: 4,
    paddingHorizontal: 9,
  },
  actionChipText: { color: ACCENT, fontSize: 12, fontWeight: "600" },
  relatedText: { color: INK_SOFT, fontSize: 12, marginTop: 6 },
  checkBox: {
    width: 22,
    height: 22,
    borderRadius: 7,
    borderWidth: 1.5,
    borderColor: "#B9BAC4",
    alignItems: "center",
    justifyContent: "center",
    marginTop: 1,
  },
  checkBoxDone: { backgroundColor: ACCENT, borderColor: ACCENT },
  checkMark: { color: "#FFFFFF", fontSize: 13, fontWeight: "700" },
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
  translationOriginal: { color: INK_SOFT, fontSize: 12, fontStyle: "italic" },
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
