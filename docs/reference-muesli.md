# Reference repo: Muesli (`muesli-main/`)

> **License: MIT** (`muesli-main/LICENSE`). Ideas *and* code may be adapted with
> attribution. Upstream: https://github.com/Muesli-HQ/muesli

## What it is

A **local-first** dictation + meeting-transcription app for **macOS on Apple Silicon**
(native Swift/AppKit/SwiftUI, no Electron, no Python). All speech-to-text runs
**on-device** via CoreML on the Neural Engine — audio never leaves the machine unless
the user opts into a cloud summary provider.

## Core flows

**Dictation:** hold hotkey (or double-tap for hands-free) → speak → release → text
pasted at cursor. ~0.13 s latency with Parakeet TDT on the Neural Engine.

**Meetings:** capture mic ("You") + system audio ("Others", via CoreAudio process tap /
ScreenCaptureKit) → Silero VAD splits mic audio at natural pauses → chunked local
transcription during the meeting → pyannote speaker diarization → AI meeting notes via
OpenAI / OpenRouter / ChatGPT OAuth / local Ollama.

## Architecture

```
native/MuesliNative/Sources/
├── MuesliNativeApp/                 # ~50 Swift files
│   ├── MuesliController.swift       # central orchestrator
│   ├── TranscriptionRuntime.swift   # routes to ASR backends + post-processing
│   ├── FluidAudioBackend.swift      # Parakeet TDT on ANE
│   ├── WhisperKitBackend.swift      # Whisper via WhisperKit (CoreML/ANE)
│   ├── Qwen3AsrBackend.swift        # Qwen3 ASR (macOS 15+)
│   ├── Qwen3PostProcessor.swift     # on-device GGUF LLM for dictation cleanup
│   ├── MeetingSummaryClient.swift   # OpenAI / OpenRouter / ChatGPT summaries
│   ├── HotkeyMonitor.swift          # global modifier-key hotkey
│   └── PasteController.swift        # clipboard-preserving Cmd+V paste
├── MuesliCore/                      # SQLite (WAL) storage, path resolution
└── MuesliCLI/                       # agent-friendly CLI, JSON on stdout
```

- **State/storage:** SQLite (WAL mode) via the C API; config as snake_case JSON in
  `~/Library/Application Support/Muesli/`.
- **11 local ASR models**, downloaded on demand from HuggingFace: Parakeet v2/v3,
  Whisper Tiny→Large-Turbo (WhisperKit), Cohere Transcribe 2B, Nemotron 3.5,
  SenseVoice Small, Qwen3 ASR, Indic ASR.
- **Summaries (BYOK or local):** OpenAI key, **OpenRouter key**, ChatGPT
  subscription OAuth (PKCE), or **local Ollama** — a 4-backend LLM abstraction.
- **Post-processing:** filler-word removal ("uh", "um", "er", "hmm"), personal
  dictionary with Jaro-Winkler fuzzy matching, optional on-device GGUF LLM cleanup.
- **Testing culture:** 1,148 Swift tests across 120 suites; CI on macOS 15 runners;
  release = sign → notarize → staple → DMG.
- **`muesli-cli`:** exposes meetings/dictations as versioned JSON so coding agents can
  read transcripts and write notes back. A genuinely novel idea worth copying.

## What Yapping takes from Muesli (MIT — adapt with attribution)

1. **Local-first as the default posture** — cloud is opt-in, not the base case.
2. **The post-processing pipeline** — filler removal → personal dictionary →
   optional LLM cleanup. Re-implemented in TS/Dart in `packages/*`.
3. **The multi-backend LLM abstraction** for notes/cleanup (OpenAI-compatible +
   OpenRouter + local) — Yapping ships OpenRouter + any OpenAI-compatible endpoint,
   which covers Ollama (`http://localhost:11434/v1`) for free.
4. **Model-catalog-as-data** — models/languages are data, not code branches.
5. **The JSON-first CLI contract** idea (`{ok, command, data|error, meta}` envelope) —
   on the roadmap for Yapping desktop builds.

## What we deliberately do differently

- Muesli's local ASR is CoreML/ANE — **Apple-only by construction**. Yapping's local
  story must be portable: whisper.cpp (GGUF) natively, transformers.js on web, and any
  OpenAI-compatible local server (whisper.cpp server, faster-whisper, Speaches) on
  desktop. See `docs/local-ai.md`.
- Meeting capture (system audio, diarization, calendar) is macOS-deep and **out of
  scope for Yapping v1**; dictation is the portable core. Meetings are on the roadmap
  per-platform.
