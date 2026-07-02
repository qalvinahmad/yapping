# Roadmap

## v0.1 (this repo, scaffolded)

- [x] `spec/` provider contract + shared prompts
- [x] TypeScript core (`packages/core`): 4 providers, fallback, post-processing, tests
- [x] Dart core (`packages/yapping_core`): mirror of the above, tests
- [x] Web app: record → transcribe (local transformers.js **or** cloud) → cleanup → copy
- [x] Flutter app (Android/iOS/Windows/macOS): record → cloud/local-server transcribe → copy
- [x] Expo RN app (Android/iOS): record → cloud transcribe → copy
- [x] Docs for both reference repos, architecture, providers, local AI
- [x] CI: TS build+test, Dart analyze+test, Flutter analyze

## v0.2 — parity essentials

- [ ] History persistence in all apps (web has localStorage; add sqflite / AsyncStorage)
- [ ] Personal dictionary UI (core already implements the replacement engine)
- [ ] Press-and-hold vs toggle recording modes everywhere (web has hold-space)
- [ ] Provider fallback UI (core orchestrator is done; expose secondary picker)
- [ ] Secure key storage upgrade: flutter_secure_storage / expo-secure-store

## v0.3 — local AI on mobile

- [ ] Flutter: `whisper_ggml` provider + model download manager
- [ ] RN: `whisper.rn` provider (requires Expo dev build)
- [ ] Model catalog UI (download/delete/switch — Muesli's Models tab pattern)

## v0.4 — desktop power features (Flutter Windows/macOS)

- [ ] Global hotkey (`hotkey_manager`) + auto-paste (platform channels;
      macOS needs Accessibility permission — see OpenWispher's CGEvent approach)
- [ ] Menu-bar / tray mode
- [ ] `yapping-cli` with Muesli's JSON envelope (`{ok, command, data|error, meta}`)

## v1.0 — release

- [ ] Play Store + Samsung Galaxy Store (Flutter build)
- [ ] Web deploy (Vercel)
- [ ] Windows installer (msix), macOS DMG (signing/notarization)
- [ ] Meeting transcription (long-form chunked, per-platform audio capture) — stretch

## Non-goals for now

- System-audio capture / diarization on mobile (macOS-native apps like Muesli do this
  better; revisit post-1.0)
- Bundled API keys or server-side proxy — Yapping stays BYOK and serverless
