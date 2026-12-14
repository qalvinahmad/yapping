# Yapping architecture

Yapping is a cross-platform dictation + second-brain app: record speech, transcribe
with local AI or a cloud provider, clean the text up, **understand** it (Capture
Engine → typed intents), **remember** it (Memory Engine → embeddings + auto-link),
and **act** on it (Action Engine → real reminders/calendar/email). One product, five
ecosystems, three shared cores.

```
Mic → Whisper (local/cloud) → transcript → post-process → LLM capture
                                                               ↓
                                                     CapturedItem[] → AI Inbox
                                                               ↓                 ↓
                                            embed + auto-link (Memory)   plan + do (Action)
                                                               ↓                 ↓
                                                     "Related: …" chip    reminder / calendar
                                                                          / email
```

## The reuse model

Everything that *can* be platform-agnostic lives in a shared core. Everything that
touches hardware (mic, hotkeys, clipboard, filesystem) stays thin and per-app.

```
┌──────────────────────────────────────────────────────────────────────┐
│                          spec/  (source of truth)                    │
│     provider contract · model/language catalog · shared prompts      │
└──────────┬──────────────────────────┬─────────────────────┬──────────┘
           │        implemented three times                 │
 ┌─────────▼──────────┐    ┌──────────▼─────────┐  ┌────────▼─────────┐
 │  packages/core     │    │ packages/          │  │ packages/        │
 │  TypeScript        │    │  yapping_core      │  │  YappingCore     │
 │  (web + React      │    │  Dart (Flutter)    │  │  Swift Package   │
 │   Native + Node)   │    │                    │  │  (iOS, macOS)    │
 └───┬──────────┬─────┘    └─────────┬──────────┘  └────────┬─────────┘
     │          │                    │                      │
┌────▼────┐ ┌───▼───────┐   ┌────────▼────────┐   ┌─────────▼────────┐
│ apps/web│ │apps/mobile│   │ apps/flutter_app│   │   apps/apple     │
│ React   │ │ Expo RN   │   │ Flutter         │   │ SwiftUI          │
│ (Web)   │ │ (Android) │   │ (Windows/Linux, │   │ (iOS + macOS     │
│         │ │           │   │  runs anywhere) │   │  targets)        │
└─────────┘ └───────────┘   └─────────────────┘   └──────────────────┘
```

### Ecosystem coverage matrix (native-first)

| Ecosystem | Primary app | UI | Local AI | Cloud STT |
|---|---|---|---|---|
| **iOS** | `apps/apple` | Swift/SwiftUI | Apple Speech (on-device on iOS 26+); WhisperKit roadmap | ✅ |
| **macOS** | `apps/apple` | Swift/SwiftUI | Apple Speech (on-device on macOS 26+), local whisper server; WhisperKit roadmap | ✅ |
| **Web** | `apps/web` | React `.tsx` | transformers.js (WASM/WebGPU) | ✅ |
| **Android** | `apps/mobile` | React Native | cloud today; whisper.rn blocked on WAV recorder | ✅ |
| **Windows/Linux** | `apps/flutter_app` | Flutter | whisper.cpp FFI (`whisper_ggml`) + local server | ✅ |

Secondary coverage: the Flutter app also builds for Android/iOS/macOS (with
on-device whisper.cpp everywhere), and the RN app runs on iOS where its
whisper.rn local mode works in a dev build. See `docs/platform-guide.md`.

## What lives in the cores (identical behavior, three languages)

1. **Types** — `AudioSource`, `TranscriptionRequest/Result`, `SttProvider`,
   `TranscriptionException` with a `shouldTryFallback` policy.
2. **Providers**
   - `OpenAICompatibleStt` — one client covers OpenAI, **Groq**, and **any local
     OpenAI-compatible server** (whisper.cpp server, faster-whisper, Speaches, LM Studio).
     Presets ship for Groq and localhost.
   - `DeepgramStt` — raw-bytes upload, `nova-3`/`nova-2`/`flux`.
   - `ElevenLabsStt` — multipart, `scribe_v2`/`scribe_v1`.
   - `OpenRouterStt` — audio-capable chat models (e.g. Gemini Flash) via
     `input_audio` content parts; also the **LLM backend** for cleanup/summaries.
3. **Fallback orchestrator** — primary → timeout (default 8 s) → secondary, retrying
   only on timeout / HTTP 429 / HTTP 5xx / network errors (policy from OpenWispher).
4. **Post-processing pipeline** (from Muesli) — filler-word removal → personal
   dictionary replacements → optional LLM cleanup via OpenRouter/OpenAI-compatible.
5. **Capture Engine** (`spec/capture-contract.md`) — `extractIntents()` sends the
   cleaned transcript to an LLM (OpenRouter or **local Ollama** via the same
   client, keyless) and parses the reply into typed `CapturedItem`s. Apps render
   these in the AI Inbox.
6. **LLM utilities** — `complete()` (generic), `cleanup()`, `translate()`,
   `summarize()` on the OpenRouter client.
7. **Memory Engine** (`spec/memory-action-contract.md`) — `EmbeddingsClient`
   (OpenAI-compatible `/embeddings`, keyless against local Ollama) +
   `cosineSimilarity`/`findRelated` for auto-linking new captures to related
   earlier ones. Storage (IndexedDB / sqlite3 / expo-sqlite / SQLite3 C API)
   is app-side; the ranking math is shared.
8. **Action Engine** (same spec) — `resolveSpokenDate` turns "besok"/"Jumat"/
   "jam 3 sore" into a real `Date`; `planAction` decides reminder vs. calendar
   vs. nothing per `CapturedKind`; `buildGoogleCalendarUrl`/`buildMailtoUrl`/
   `buildIcsEvent` are the portable artifacts apps hand to the OS. The Swift
   app additionally uses EventKit directly for real Reminders/Calendar entries.
9. **Prompts** — one set in `spec/prompts/`, embedded verbatim in all cores.

## What stays per-app (thin platform layer)

| Concern | Web | Expo RN | Flutter | Swift (apple) |
|---|---|---|---|---|
| Recording | `MediaRecorder` | `expo-audio` | `record` plugin | `AVAudioRecorder` |
| Local ASR | transformers.js | `whisper.rn` (iOS dev build) | `whisper_ggml` (FFI) | Apple Speech, local server; WhisperKit roadmap |
| Key storage | `localStorage` | `expo-secure-store` | `flutter_secure_storage` | Keychain |
| Other settings | `localStorage` | `AsyncStorage` | `shared_preferences` | `UserDefaults` |
| Output | clipboard API | clipboard | clipboard + auto-paste | pasteboard; auto-paste on macOS |
| Hotkey | in-page key hold | n/a (foreground app) | ✅ `hotkey_manager` (Alt+Space) | ✅ macOS: `RegisterEventHotKey` (⌥Space), floating status pill |
| Memory store | IndexedDB | `expo-sqlite` | `sqlite3` (FFI) | SQLite3 C API |
| Action Engine | Google Calendar URL + `.ics` download + mailto | Google Calendar URL + mailto (`Linking`) | Google Calendar URL + mailto (`url_launcher`) | ✅ native EventKit reminders/events + mailto |

On Apple platforms the hardware code is its own library, `YappingPlatform` (recorder, Apple
Speech, hotkey, auto-paste), next to `YappingCore` in the same Swift package.

## Security rules (non-negotiable)

- API keys are **user-supplied (BYOK)** and stored on-device only — Keychain on
  Apple platforms, Keystore-backed SecureStore on Android, DPAPI on Windows,
  localStorage on web (browsers have no OS keychain). They are **never**
  compiled in, never sent anywhere except the provider.
- No `NEXT_PUBLIC_*` / `EXPO_PUBLIC_*` style secrets anywhere in this repo.
- No analytics by default.

## Why three cores instead of one?

Flutter cannot consume a TypeScript package, Swift apps cannot consume Dart, and
web/RN cannot consume either. The alternative (FFI to a shared Rust/C core) is
heavier than the logic justifies — each core is ~1k lines of HTTP clients + text
processing, and idiomatic APIs per language beat binding glue at this size.
`spec/` keeps the three implementations honest; all test suites assert the same
fixtures (see the "shared test fixtures" section of the spec).
