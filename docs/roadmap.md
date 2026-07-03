# Roadmap

## v0.1 — foundation (shipped)

- [x] `spec/` provider contract + shared prompts
- [x] TypeScript core (`packages/core`): 4 providers, fallback, post-processing, tests
- [x] Dart core (`packages/yapping_core`): mirror of the above, tests
- [x] Web app: record → transcribe (local transformers.js **or** cloud) → cleanup → copy
- [x] Flutter app: record → cloud/local-server transcribe → copy
- [x] Expo RN app: record → cloud transcribe → copy
- [x] Docs for both reference repos, architecture, providers, local AI
- [x] CI: TS build+test, Dart analyze+test, Flutter analyze

## v0.2 — security & desktop power + native-first restructure (shipped)

- [x] Secure key storage: `flutter_secure_storage` (Keychain/Keystore/DPAPI),
      `expo-secure-store`, Keychain in the Swift app — with migration from v0.1 storage
- [x] Flutter desktop: global hotkey (`hotkey_manager`, Alt+Space default,
      recorder UI in Settings) + auto-paste (`keypress_simulator`, Cmd/Ctrl+V,
      macOS Accessibility flow)
- [x] Flutter: on-device whisper.cpp via `whisper_ggml` FFI — all platforms
      (tiny/base/small, auto-download from HuggingFace)
- [x] RN: `whisper.rn` local provider (iOS dev build; WAV via LINEARPCM)
- [x] **Swift core** (`packages/YappingCore`) — third implementation, same fixtures
- [x] **SwiftUI app** (`apps/apple`) — iOS + macOS targets via XcodeGen
- [x] `docs/platform-guide.md` — per-platform usage + reuse guide

## v0.3 — Capture Engine: Voice → Understanding → Inbox (shipped)

- [x] `spec/capture-contract.md` + capture/translate prompts
- [x] `extractIntents()` in all three cores — LLM → typed `CapturedItem[]`
      (task/idea/reminder/journal/note/question/shopping/event), robust JSON
      parsing, shared fixtures in all test suites
- [x] `OpenRouterClient.complete()` (keyless-capable → **local Ollama** works
      as the understanding LLM) + `translate()` in all cores
- [x] **AI Inbox** in all four apps: captured items with kind chips, due/person/
      project/tags/mood metadata, done-toggle, delete, clear, persisted locally
- [x] LLM endpoint setting in all apps (Ollama URL; empty = OpenRouter)

## v0.4 — parity essentials

- [ ] Personal dictionary UI in all apps (cores already implement the engine)
- [ ] Press-and-hold vs toggle recording modes everywhere
- [ ] Provider fallback UI (orchestrators are done; expose secondary picker)
- [ ] History: favorites + 30-day retention (OpenWispher pattern)
- [ ] Android RN local mode: WAV/PCM recorder (e.g. react-native-audio-record)
      to unblock whisper.rn on Android
- [ ] Swift app: WhisperKit on-device ASR adapter (iOS + macOS)
- [ ] Voice commands routed from capture kinds ("cari catatan…" → search)
- [ ] Translation UI (cores already ship `translate()`)

## v0.5 — Memory & Action Engine (the second-brain layer)

- [ ] Structured store upgrade: SQLite (sqflite / GRDB / IndexedDB) replacing
      the JSON inbox stores
- [ ] Embeddings via OpenAI-compatible `/embeddings` (Ollama: nomic-embed /
      bge-m3) + local vector search — semantic recall over the inbox
- [ ] Auto-linking new captures to related old ones (knowledge graph v1)
- [ ] Action engine: reminders/calendar per platform (EventKit, Android
      intents, Windows notifications), email drafts

## v0.6 — desktop power features (Swift macOS app)

- [ ] Global hotkey (`RegisterEventHotKey`) + Escape-to-cancel
- [ ] Auto-paste via CGEvent + Accessibility permission flow
- [ ] Menu-bar mode + notch-style status overlay
- [ ] `yapping-cli` with Muesli's JSON envelope (`{ok, command, data|error, meta}`)

## v1.0 — release

- [ ] App Store (iOS) + notarized DMG (macOS, direct)
- [ ] Play Store + Samsung Galaxy Store (RN or Flutter Android build)
- [ ] Web deploy (Vercel)
- [ ] Windows installer (msix)
- [ ] Meeting transcription (long-form chunked capture) — stretch

## Non-goals for now

- System-audio capture / diarization on mobile (macOS-native apps like Muesli do this
  better; revisit post-1.0)
- Bundled API keys or server-side proxy — Yapping stays BYOK and serverless
