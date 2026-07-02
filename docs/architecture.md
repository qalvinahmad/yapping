# Yapping architecture

Yapping is a cross-platform dictation app ("WisprFlow-style"): record speech, transcribe
with local AI or a cloud provider, clean the text up, and hand it to the user (clipboard /
paste / share sheet). One product, five ecosystems, two shared cores.

## The reuse model

Everything that *can* be platform-agnostic lives in a shared core. Everything that
touches hardware (mic, hotkeys, clipboard, filesystem) stays thin and per-app.

```
┌────────────────────────────────────────────────────────────────┐
│                        spec/  (source of truth)                │
│   provider contract · model/language catalog · shared prompts  │
└──────────────┬─────────────────────────────┬───────────────────┘
               │ implemented twice           │
     ┌─────────▼──────────┐        ┌─────────▼──────────┐
     │  packages/core     │        │ packages/yapping_core │
     │  TypeScript        │        │  Dart               │
     │  (web + React      │        │  (Flutter)          │
     │   Native + Node)   │        │                     │
     └───┬──────────┬─────┘        └─────────┬───────────┘
         │          │                        │
   ┌─────▼───┐ ┌────▼──────┐         ┌───────▼────────┐
   │ apps/web│ │apps/mobile│         │ apps/flutter_app│
   │ React   │ │ Expo RN   │         │ Flutter         │
   │ (Web)   │ │ (Android, │         │ (Android, iOS,  │
   │         │ │  iOS)     │         │  Windows, macOS)│
   └─────────┘ └───────────┘         └────────────────┘
```

### Ecosystem coverage matrix

| Ecosystem | App | Local AI | Cloud STT | Notes |
|---|---|---|---|---|
| **Android** | Flutter **and** Expo RN | whisper.cpp (`whisper_ggml` / `whisper.rn`) | ✅ | two implementations, same spec |
| **iOS** | Flutter **and** Expo RN | whisper.cpp bindings | ✅ | |
| **Web** | React (Vite) | transformers.js (WASM/WebGPU Whisper) | ✅ | in-browser, no server |
| **Windows** | Flutter desktop | local OpenAI-compatible server (whisper.cpp server) | ✅ | |
| **macOS** | Flutter desktop | local server; native ref apps in `muesli-main/` | ✅ | Muesli/OpenWispher remain the "pro" native macOS options |

## What lives in the cores (identical behavior, two languages)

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
5. **Prompts** — one set in `spec/prompts/`, embedded verbatim in both cores.

## What stays per-app (thin platform layer)

| Concern | Web | Expo RN | Flutter |
|---|---|---|---|
| Recording | `MediaRecorder` | `expo-av` | `record` plugin |
| Local ASR | transformers.js | `whisper.rn` (optional) | `whisper_ggml` / local server |
| Settings storage | `localStorage` | `AsyncStorage` | `shared_preferences` |
| Output | clipboard API | clipboard + share | clipboard |
| Hotkey | in-page key hold | n/a (foreground app) | desktop: `hotkey_manager` (roadmap) |

## Security rules (non-negotiable)

- API keys are **user-supplied (BYOK)** and stored on-device only
  (localStorage / AsyncStorage / shared_preferences; Keychain/Keystore upgrade on the
  roadmap). They are **never** compiled in, never sent anywhere except the provider.
- No `NEXT_PUBLIC_*` / `EXPO_PUBLIC_*` style secrets anywhere in this repo.
- No analytics by default.

## Why two cores instead of one?

Flutter cannot consume a TypeScript package, and web/RN cannot consume Dart. The
alternative (FFI to a shared Rust/C core) is heavier than the logic justifies — the
core is ~1k lines of HTTP clients + text processing. `spec/` keeps the two
implementations honest; both test suites assert the same fixtures.
