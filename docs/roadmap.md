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

- [x] **Translation UI (shipped)** — `translateEnabled` + `translateTargetLanguage`
      setting in all four apps; runs `OpenRouterClient.translate()` (already
      shipped in v0.3) after cleanup and independently of Capture (Inbox items
      always keep the speaker's original language); result card shows the
      translation as the primary text with "Original: …" below it, and the
      translated text — not the raw transcript — is what gets copied/pasted.
      No core changes needed, purely app-layer wiring.
- [ ] Personal dictionary UI in all apps (done in the Swift app; cores already implement the engine)
- [ ] Press-and-hold vs toggle recording modes everywhere
- [ ] Provider fallback UI (orchestrators are done; expose secondary picker)
- [ ] History: favorites + 30-day retention (OpenWispher pattern)
- [ ] Android RN local mode: WAV/PCM recorder (e.g. react-native-audio-record)
      to unblock whisper.rn on Android
- [ ] Swift app: WhisperKit on-device ASR adapter (iOS + macOS)
- [x] **Voice Commands (shipped)** — `spec/commands-contract.md` +
      `matchVoiceCommand()` in all three cores: deterministic regex match
      (id+en) on the **raw transcript**, before cleanup/capture/translation —
      `add_task` ("tambah tugas…"), `search` ("cari…"), `summarize`
      ("ringkas…"). Opt-in via a "Voice Commands" setting (default off) to
      avoid misfiring on normal dictation. Wired into all four apps: a match
      adds straight to the Inbox, filters it with a "Search: …" header, or
      summarizes the last 5 History entries via the LLM — skipping the
      dictation pipeline entirely.

## v0.5 — Memory & Action Engine (the second-brain layer, shipped)

- [x] `spec/memory-action-contract.md` — embeddings API, cosine/`findRelated`,
      `resolveSpokenDate` (id+en: besok/lusa/weekdays/jam N/HH:MM), `planAction`,
      Google Calendar URL / mailto / ICS builders — shared fixtures in all 3 cores
- [x] `EmbeddingsClient` in all three cores — OpenAI-compatible `/embeddings`,
      keyless against local Ollama (`nomic-embed-text`), OpenAI as cloud fallback
- [x] Structured store upgrade, one per platform (no shared library — each
      platform's native SQL/KV store was the pragmatic choice):
      **web** → IndexedDB (`memory_items`/`memory_links` object stores),
      **Flutter** → `sqlite3` + `sqlite3_flutter_libs` (all platforms via FFI),
      **RN** → `expo-sqlite`, **Swift** → SQLite3 C API directly (no package).
      Each store migrates the v0.3 JSON inbox on first open.
- [x] Auto-linking: on capture, embed the item, `findRelated()` against stored
      vectors (threshold 0.6, top 3), persist as undirected links, display as
      "Related: …" under each inbox item in all four apps
- [x] Action Engine, per platform:
      **Swift** → real EventKit reminders/calendar events (`ActionEngine.swift`,
      handles iOS 16/macOS 13 legacy + iOS 17/macOS 14 FullAccess permission APIs)
      plus mailto; **web/Flutter/RN** → Google Calendar prefilled-event URL
      (portable without extra native permissions) plus mailto; web additionally
      offers a downloadable `.ics` for the "reminder" action.
- [x] Settings: "Memory Engine" toggle + OpenAI-key fallback field in all four apps

## v0.6 — desktop power features (Swift macOS app)

- [x] Global hotkey (`RegisterEventHotKey`): tap or hold, Escape to cancel, three presets
- [x] Auto-paste via CGEvent + Accessibility permission flow
- [x] Floating status pill (`StatusPill.swift`)
- [x] Apple Speech provider, on-device on macOS/iOS 26+
- [ ] Free choice of shortcut (today: ⌥Space, ⌃⌥Space or ⇧⌥Space)
- [ ] Menu-bar mode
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
