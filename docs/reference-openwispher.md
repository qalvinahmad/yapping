# Reference repo: OpenWispher (`openwispher-main/`)

> **License status: NO LICENSE FILE.** The repository contains no `LICENSE` file and the
> README does not declare one. Under copyright law that means **all rights reserved** —
> code from this repo **must not be copied** into Yapping. We use it only as
> *architectural inspiration* (ideas, flow, provider catalog), which is not copyrightable.
> Upstream: https://github.com/maker-or/openwispher

## What it is

An open-source alternative to WisprFlow / SuperWhisper for **macOS only** (Swift 5.9+,
SwiftUI, macOS 14+). Cloud-based speech-to-text: press a global hotkey, speak, and the
transcription is pasted into whatever app has focus.

## Core flow

```
Global hotkey (⌥ Space)
  → AVFoundation records mic to temp .m4a (AAC, 16 kHz mono)
  → release / toggle stops recording
  → audio uploaded to the selected cloud STT provider
  → text copied to clipboard + auto-pasted via Accessibility API (CGEvent Cmd+V)
  → floating "notch" overlay shows Listening → Processing → Copied!
```

## Architecture

- **Pattern:** feature-based folders, MVVM per feature, Swift `@Observable` state,
  `@MainActor` for UI.
- **Provider clients as actors:** `GroqAPIClient`, `ElevenLabsAPIClient`,
  `DeepgramAPIClient`, `SarvamAPIClient` — one actor per provider for thread safety.
- **Provider abstraction** (`TranscriptionProvider.swift`): a protocol with
  `transcribe(audioData:fileName:) async throws -> String` + `isConfigured`,
  a `TranscriptionProviderType` enum carrying model/language catalogs per provider,
  and a unified `TranscriptionError` enum with a `shouldTryFallback` policy
  (retry on timeout, HTTP 429, HTTP 5xx, network errors; don't retry on bad key /
  empty transcription / decode errors).
- **Fallback orchestrator** (`TranscriptionService.swift`): primary provider with a
  configurable per-attempt timeout (default 8 s); on retryable failure, retries once
  through a user-configured secondary provider.
- **Hotkeys:** Carbon `RegisterEventHotKey` for the global hotkey; `NSEvent` local
  monitor for Escape-to-cancel. Two activation modes: toggle and press-and-hold.
- **Persistence:** SwiftData for transcription history (30-day auto-cleanup, favorites
  exempt), Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) for API keys,
  UserDefaults for settings.
- **Analytics:** PostHog with `personProfiles = .never` (no PII).
- **Auto-update:** checks GitHub Releases, verifies DMG SHA-256.

## Supported providers (cloud STT)

| Provider | Default model | Notes |
|---|---|---|
| Groq | `whisper-large-v3` | OpenAI-compatible `/audio/transcriptions` endpoint |
| ElevenLabs | `scribe_v2` (+ `scribe_v1`) | 90+ languages, auto-detect |
| Deepgram | `nova-3` (+ `nova-2`, `flux`) | `flux` is English-only streaming; API model id `flux-general-en` |
| Sarvam | `saaras:v3` (+ `v2.5`) | Indian-language-first |

Language selection is per-provider and per-model (e.g. Deepgram nova-2 vs nova-3 have
different language lists; `auto` is the default nearly everywhere).

## Key source files

```
dhavnii/Features/Transcription/
├── TranscriptionProvider.swift   # protocol + provider/model/language catalog + error policy
├── TranscriptionService.swift    # provider registry + fallback orchestration
├── AudioRecorder.swift           # AVFoundation temp .m4a recording
├── GroqAPIClient.swift           # actor, multipart upload
├── DeepgramAPIClient.swift       # actor, raw-bytes upload
├── ElevenLabsAPIClient.swift     # actor, multipart upload
└── SarvamAPIClient.swift         # actor
dhavnii/Features/Hotkeys/HotkeyManager.swift    # Carbon hotkey + Escape monitor
dhavnii/Features/Clipboard/ClipboardManager.swift # CGEvent Cmd+V auto-paste
dhavnii/Core/Security/SecureStorage.swift       # Keychain wrapper
```

## What Yapping takes from OpenWispher (ideas only, no code)

1. **The provider contract** — a tiny `transcribe(audio) -> text` interface +
   `isConfigured`, with a per-provider model/language catalog. Yapping re-expresses
   this in TypeScript (`packages/core`) and Dart (`packages/yapping_core`).
2. **The fallback policy** — timeout default 8 s; retry through a secondary provider
   only on timeout / 429 / 5xx / network errors.
3. **Two activation modes** — toggle vs press-and-hold, and Escape/cancel that discards
   audio without transcribing.
4. **Provider/model/language catalog data** — provider capabilities are public API
   facts, re-encoded in `spec/`.

## What we deliberately do differently

- **Local-first option** (OpenWispher is cloud-only) — see `docs/local-ai.md`.
- **Cross-platform** instead of macOS-only.
- **OpenRouter** as an additional STT (audio-input chat models) and as the LLM
  post-processing/cleanup backend.
- No analytics by default.
