import { useCallback, useEffect, useRef, useState } from "react";

import { CheckIcon, CopyIcon, MicIcon, SettingsIcon, StopIcon, TrashIcon } from "./icons.js";
import { loadInbox, saveInbox, withCaptured, type InboxItem } from "./inbox.js";
import {
  DEFAULT_SETTINGS,
  PROVIDER_LABELS,
  loadSettings,
  saveSettings,
  type ProviderChoice,
  type Settings,
} from "./settings.js";
import { transcribeBlob } from "./transcribe.js";

interface HistoryItem {
  id: string;
  text: string;
  provider: string;
  createdAt: string;
}

const HISTORY_KEY = "yapping.history.v1";

function loadHistory(): HistoryItem[] {
  try {
    return JSON.parse(localStorage.getItem(HISTORY_KEY) ?? "[]") as HistoryItem[];
  } catch {
    return [];
  }
}

type Phase = "idle" | "recording" | "processing";

export default function App() {
  const [settings, setSettings] = useState<Settings>(loadSettings);
  const [phase, setPhase] = useState<Phase>("idle");
  const [status, setStatus] = useState("");
  const [error, setError] = useState("");
  const [result, setResult] = useState("");
  const [history, setHistory] = useState<HistoryItem[]>(loadHistory);
  const [inbox, setInbox] = useState<InboxItem[]>(loadInbox);
  const [showSettings, setShowSettings] = useState(false);
  const [copied, setCopied] = useState(false);

  // Persist outside the updaters — StrictMode double-invokes them in dev.
  useEffect(() => {
    saveInbox(inbox);
  }, [inbox]);

  const recorderRef = useRef<MediaRecorder | null>(null);
  const chunksRef = useRef<Blob[]>([]);
  const cancelledRef = useRef(false);

  const updateSettings = (patch: Partial<Settings>) => {
    setSettings((prev) => {
      const next = { ...prev, ...patch };
      saveSettings(next);
      return next;
    });
  };

  const pushHistory = (text: string, provider: string) => {
    setHistory((prev) => {
      const next = [
        { id: crypto.randomUUID(), text, provider, createdAt: new Date().toISOString() },
        ...prev,
      ].slice(0, 100);
      localStorage.setItem(HISTORY_KEY, JSON.stringify(next));
      return next;
    });
  };

  const clearHistory = () => {
    localStorage.removeItem(HISTORY_KEY);
    setHistory([]);
  };

  const startRecording = useCallback(async () => {
    setError("");
    setResult("");
    cancelledRef.current = false;
    try {
      const stream = await navigator.mediaDevices.getUserMedia({ audio: true });
      const mimeType = MediaRecorder.isTypeSupported("audio/webm")
        ? "audio/webm"
        : "audio/mp4";
      const recorder = new MediaRecorder(stream, { mimeType });
      chunksRef.current = [];
      recorder.ondataavailable = (event) => {
        if (event.data.size > 0) chunksRef.current.push(event.data);
      };
      recorder.onstop = async () => {
        stream.getTracks().forEach((track) => track.stop());
        if (cancelledRef.current) {
          setPhase("idle");
          setStatus("");
          return;
        }
        setPhase("processing");
        const blob = new Blob(chunksRef.current, { type: mimeType });
        try {
          const outcome = await transcribeBlob(blob, mimeType, settings, setStatus);
          setResult(outcome.text);
          pushHistory(outcome.text, outcome.providerLabel);
          if (outcome.captured.length > 0) {
            const captured = outcome.captured;
            setInbox((prev) => withCaptured(prev, captured));
          }
          try {
            await navigator.clipboard.writeText(outcome.text);
            setStatus("Copied to clipboard");
          } catch {
            setStatus("Done — copy manually below");
          }
        } catch (e) {
          setError(e instanceof Error ? e.message : String(e));
          setStatus("");
        } finally {
          setPhase("idle");
        }
      };
      recorder.start();
      recorderRef.current = recorder;
      setPhase("recording");
      setStatus("Listening… press Esc to cancel");
    } catch (e) {
      setError(e instanceof Error ? e.message : String(e));
    }
  }, [settings]);

  const stopRecording = useCallback((cancel = false) => {
    cancelledRef.current = cancel;
    recorderRef.current?.stop();
    recorderRef.current = null;
  }, []);

  // Escape cancels an active recording without transcribing (OpenWispher behavior).
  useEffect(() => {
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === "Escape" && phase === "recording") {
        stopRecording(true);
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [phase, stopRecording]);

  const copyResult = async () => {
    await navigator.clipboard.writeText(result);
    setCopied(true);
    setTimeout(() => setCopied(false), 1500);
  };

  const needsKey: Partial<Record<ProviderChoice, keyof Settings>> = {
    groq: "groqApiKey",
    openai: "openaiApiKey",
    deepgram: "deepgramApiKey",
    elevenlabs: "elevenlabsApiKey",
    openrouter: "openrouterApiKey",
  };
  const keyField = needsKey[settings.provider];
  const missingKey = keyField ? !(settings[keyField] as string) : false;

  return (
    <div className="app">
      <header className="header">
        <div className="brand">
          <span className="brand-dot" />
          <h1>Yapping</h1>
        </div>
        <button
          className="ghost-button"
          onClick={() => setShowSettings((v) => !v)}
          aria-label="Settings"
          title="Settings"
        >
          <SettingsIcon />
        </button>
      </header>

      {showSettings && (
        <section className="card settings">
          <label>
            Provider
            <select
              value={settings.provider}
              onChange={(e) => updateSettings({ provider: e.target.value as ProviderChoice })}
            >
              {Object.entries(PROVIDER_LABELS).map(([id, label]) => (
                <option key={id} value={id}>
                  {label}
                </option>
              ))}
            </select>
          </label>

          <label>
            Language
            <select
              value={settings.language}
              onChange={(e) => updateSettings({ language: e.target.value })}
            >
              <option value="auto">Auto-detect</option>
              <option value="id">Indonesian</option>
              <option value="en">English</option>
              <option value="ja">Japanese</option>
              <option value="ko">Korean</option>
              <option value="zh">Chinese</option>
              <option value="es">Spanish</option>
              <option value="fr">French</option>
              <option value="de">German</option>
            </select>
          </label>

          {settings.provider === "groq" && (
            <label>
              Groq API key
              <input
                type="password"
                value={settings.groqApiKey}
                onChange={(e) => updateSettings({ groqApiKey: e.target.value })}
                placeholder="gsk_…"
              />
            </label>
          )}
          {settings.provider === "openai" && (
            <label>
              OpenAI API key
              <input
                type="password"
                value={settings.openaiApiKey}
                onChange={(e) => updateSettings({ openaiApiKey: e.target.value })}
                placeholder="sk-…"
              />
            </label>
          )}
          {settings.provider === "deepgram" && (
            <label>
              Deepgram API key
              <input
                type="password"
                value={settings.deepgramApiKey}
                onChange={(e) => updateSettings({ deepgramApiKey: e.target.value })}
              />
            </label>
          )}
          {settings.provider === "elevenlabs" && (
            <label>
              ElevenLabs API key
              <input
                type="password"
                value={settings.elevenlabsApiKey}
                onChange={(e) => updateSettings({ elevenlabsApiKey: e.target.value })}
              />
            </label>
          )}
          {settings.provider === "local-server" && (
            <label>
              Server URL
              <input
                type="text"
                value={settings.localServerUrl}
                onChange={(e) => updateSettings({ localServerUrl: e.target.value })}
                placeholder="http://127.0.0.1:8080/v1"
              />
            </label>
          )}
          {(settings.provider === "openrouter" || settings.llmCleanup) && (
            <label>
              OpenRouter API key
              <input
                type="password"
                value={settings.openrouterApiKey}
                onChange={(e) => updateSettings({ openrouterApiKey: e.target.value })}
                placeholder="sk-or-…"
              />
            </label>
          )}

          <label className="row">
            <input
              type="checkbox"
              checked={settings.llmCleanup}
              onChange={(e) => updateSettings({ llmCleanup: e.target.checked })}
            />
            LLM cleanup after transcription
          </label>

          <label className="row">
            <input
              type="checkbox"
              checked={settings.captureEnabled}
              onChange={(e) => updateSettings({ captureEnabled: e.target.checked })}
            />
            AI Capture — extract tasks, ideas &amp; notes into the Inbox
          </label>

          {(settings.llmCleanup || settings.captureEnabled) && (
            <label>
              LLM endpoint (optional — e.g. Ollama http://localhost:11434/v1; empty = OpenRouter)
              <input
                type="text"
                value={settings.llmBaseUrl}
                onChange={(e) => updateSettings({ llmBaseUrl: e.target.value })}
                placeholder="http://localhost:11434/v1"
              />
            </label>
          )}

          <p className="hint">
            Keys are stored only in this browser and sent only to the provider you pick.
          </p>
          <button className="ghost-button danger" onClick={() => {
            updateSettings(DEFAULT_SETTINGS);
          }}>
            Reset settings
          </button>
        </section>
      )}

      <main className="main">
        <button
          className={`record-button ${phase}`}
          onClick={() => (phase === "recording" ? stopRecording() : startRecording())}
          disabled={phase === "processing" || missingKey}
          aria-label={phase === "recording" ? "Stop recording" : "Start recording"}
        >
          {phase === "recording" ? <StopIcon size={30} /> : <MicIcon size={30} />}
        </button>
        <p className="phase-label">
          {missingKey
            ? "Add an API key in Settings to use this provider"
            : phase === "idle"
              ? "Click to dictate"
              : phase === "recording"
                ? "Recording — click to finish"
                : status || "Processing…"}
        </p>
        {phase === "processing" && status && <p className="status">{status}</p>}
        {error && <p className="error">{error}</p>}

        {result && (
          <section className="card result">
            <p>{result}</p>
            <button className="ghost-button" onClick={copyResult} aria-label="Copy">
              {copied ? <CheckIcon /> : <CopyIcon />}
              <span>{copied ? "Copied" : "Copy"}</span>
            </button>
          </section>
        )}
      </main>

      {inbox.length > 0 && (
        <section className="history inbox">
          <div className="history-header">
            <h2>AI Inbox</h2>
            <button
              className="ghost-button"
              onClick={() => {
                saveInbox([]);
                setInbox([]);
              }}
              aria-label="Clear inbox"
            >
              <TrashIcon />
            </button>
          </div>
          <ul>
            {inbox.map((item) => (
              <li key={item.id} className={`card inbox-item ${item.done ? "done" : ""}`}>
                <div className="inbox-main">
                  <button
                    className="check-button"
                    aria-label={item.done ? "Mark as not done" : "Mark as done"}
                    onClick={() =>
                      setInbox((prev) => {
                        const next = prev.map((entry) =>
                          entry.id === item.id ? { ...entry, done: !entry.done } : entry,
                        );
                        saveInbox(next);
                        return next;
                      })
                    }
                  >
                    {item.done ? <CheckIcon size={14} /> : null}
                  </button>
                  <div>
                    <p className="inbox-title">{item.title}</p>
                    {item.details && <p className="inbox-details">{item.details}</p>}
                    <div className="history-meta">
                      <span className={`tag kind-${item.kind}`}>{item.kind}</span>
                      {item.due && <span>due: {item.due}</span>}
                      {item.person && <span>{item.person}</span>}
                      {item.project && <span>{item.project}</span>}
                      {item.priority && <span>{item.priority}</span>}
                      {item.mood && <span>mood: {item.mood}</span>}
                      {item.tags.map((tag) => (
                        <span key={tag} className="tag">
                          {tag}
                        </span>
                      ))}
                    </div>
                  </div>
                </div>
                <button
                  className="ghost-button"
                  aria-label="Delete item"
                  onClick={() =>
                    setInbox((prev) => {
                      const next = prev.filter((entry) => entry.id !== item.id);
                      saveInbox(next);
                      return next;
                    })
                  }
                >
                  <TrashIcon size={14} />
                </button>
              </li>
            ))}
          </ul>
        </section>
      )}

      {history.length > 0 && (
        <section className="history">
          <div className="history-header">
            <h2>History</h2>
            <button className="ghost-button" onClick={clearHistory} aria-label="Clear history">
              <TrashIcon />
            </button>
          </div>
          <ul>
            {history.map((item) => (
              <li key={item.id} className="card history-item">
                <p>{item.text}</p>
                <div className="history-meta">
                  <span>{new Date(item.createdAt).toLocaleString()}</span>
                  <span className="tag">{item.provider}</span>
                  <button
                    className="ghost-button"
                    onClick={() => navigator.clipboard.writeText(item.text)}
                    aria-label="Copy entry"
                  >
                    <CopyIcon size={14} />
                  </button>
                </div>
              </li>
            ))}
          </ul>
        </section>
      )}
    </div>
  );
}
