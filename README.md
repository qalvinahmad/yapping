<h1 align="center">Yapping</h1>

<p align="center">
  <strong>Open-source cross-platform dictation</strong><br>
  Speak anywhere · Local AI or bring-your-own-key cloud · One spec, five ecosystems
</p>

<p align="center">
  <img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT License" />
  <img src="https://img.shields.io/badge/platforms-Android%20·%20iOS%20·%20Web%20·%20Windows%20·%20macOS-lightgrey" alt="Platforms" />
</p>

---

Yapping is a WisprFlow/SuperWhisper-style dictation tool that goes further —
**Voice → Understanding → Memory → Action**: record speech → transcribe
(on-device AI or a cloud provider) → clean it up → copy/paste it anywhere, and
optionally let the **Capture Engine** turn what you said into structured
tasks, ideas, reminders, and journal entries in an **AI Inbox**
("besok beli makanan kucing, terus kepikiran bikin startup pet tracker" →
a `task` due *besok* + an `idea` — automatically, in every app, with
OpenRouter or a fully local Ollama LLM). The **Memory Engine** embeds each
captured item and auto-links it to related earlier ones ("Related: Startup
pet tracker"), and the **Action Engine** turns a task's due date into a real
reminder or calendar event — native EventKit on iOS/macOS, a one-tap Google
Calendar link elsewhere — or a ready-to-send email draft.

It was designed by studying two excellent macOS-native apps —
[Muesli](https://github.com/Muesli-HQ/muesli) (MIT, local-first) and
[OpenWispher](https://github.com/maker-or/openwispher) (cloud STT) — and
re-expressing their best ideas as a platform-neutral spec implemented in
TypeScript and Dart. See [docs/reference-muesli.md](docs/reference-muesli.md) and
[docs/reference-openwispher.md](docs/reference-openwispher.md).

## Ecosystem coverage — native-first, one spec

| Platform | App | UI toolkit | Core | Local AI |
|---|---|---|---|---|
| iOS | `apps/apple` | **Swift + SwiftUI** | `YappingCore` (Swift) | WhisperKit (roadmap) |
| macOS | `apps/apple` | **Swift + SwiftUI** | `YappingCore` (Swift) | ✅ local whisper server |
| Web | `apps/web` | **React `.tsx`** | `@yapping/core` (TS) | ✅ transformers.js in-browser |
| Android | `apps/mobile` | **React Native (Expo)** | `@yapping/core` (TS) | cloud today (see roadmap) |
| Windows / Linux | `apps/flutter_app` | **Flutter** | `yapping_core` (Dart) | ✅ whisper.cpp FFI + local server |

The Flutter app also runs on Android/iOS/macOS, and the RN app on iOS — the
table shows each app's *primary* assignment. Full per-platform instructions:
[docs/platform-guide.md](docs/platform-guide.md).

**Cloud providers (BYOK):** Groq (Whisper), Deepgram, ElevenLabs, OpenRouter
(audio-capable chat models), any OpenAI-compatible endpoint.
**Capture Engine:** transcript → typed intents (task/idea/reminder/journal/
note/question/shopping/event) → AI Inbox, powered by OpenRouter **or local
Ollama** (`spec/capture-contract.md`). **Memory Engine:** embeds each item
(`nomic-embed-text` via Ollama, or OpenAI) and auto-links related ones —
stored in IndexedDB (web), `sqlite3` (Flutter), `expo-sqlite` (RN), or SQLite3
directly (Swift). **Action Engine:** spoken dates ("besok", "Jumat", "jam 3
sore") resolved to real reminders/calendar events — EventKit on iOS/macOS,
Google Calendar links elsewhere — plus email drafts
(`spec/memory-action-contract.md`). **Post-processing:** filler-word removal,
personal dictionary, optional LLM cleanup + translation.
**Key storage:** Keychain (Apple), Keystore/SecureStore (Android), DPAPI
(Windows). **Desktop extras (Flutter):** global hotkey (Alt+Space) +
auto-paste into the focused app.

## Repository layout

```
yapping/
├── spec/                    # ⭐ source of truth: provider contract + shared prompts
├── packages/
│   ├── core/                # @yapping/core — TypeScript (web, React Native, Node)
│   ├── yapping_core/        # Dart implementation (Flutter)
│   └── YappingCore/         # Swift package (iOS, macOS)
├── apps/
│   ├── apple/               # SwiftUI app — iOS + macOS targets (XcodeGen)
│   ├── web/                 # React + Vite (Web)
│   ├── mobile/              # Expo React Native (Android-first)
│   └── flutter_app/         # Flutter (Windows/Linux-first, runs everywhere)
├── docs/                    # platform guide, architecture, providers, local AI, references
├── muesli-main/             # reference repo (MIT) — not part of the Yapping source tree
└── openwispher-main/        # reference repo (NO LICENSE — do not copy code from it)
```

The two `*-main/` folders are vendored reference material and are excluded from git
(see `.gitignore`) — clone them from upstream if you want them.

## Quick start

### iOS / macOS (Swift)

```bash
brew install xcodegen
cd apps/apple && xcodegen generate && open Yapping.xcodeproj
# schemes: Yapping-macOS, Yapping-iOS
```

### Web

```bash
npm install
npm run build -w @yapping/core
npm run dev -w yapping-web        # http://localhost:5173
```

Pick **Local (in-browser)** for zero-key on-device Whisper, or enter a Groq /
Deepgram / ElevenLabs / OpenRouter key in Settings.

### Windows / Linux (Flutter — also runs on Android/iOS/macOS)

```bash
cd apps/flutter_app
flutter pub get
flutter run                        # pick a device: windows / linux / android / ios / macos
```

### Android (React Native)

```bash
npm install && npm run build -w @yapping/core   # once, at the repo root
cd apps/mobile
npm install
npx expo start
```

### Local AI on desktop

```bash
whisper-server -m ggml-base.bin --port 8080
# then choose the "Local server" preset in any app's settings
```

More: [docs/platform-guide.md](docs/platform-guide.md) ·
[docs/local-ai.md](docs/local-ai.md) · [docs/providers.md](docs/providers.md) ·
[docs/architecture.md](docs/architecture.md) · [docs/roadmap.md](docs/roadmap.md)

## Security

- **BYOK only.** API keys live on your device, entered by you, sent only to the
  provider you chose. Nothing is bundled, proxied, or logged.
- No analytics, no telemetry.
- Local modes (web transformers.js, desktop whisper server, Ollama cleanup) work
  fully offline after the first model download.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). The golden rule: `spec/` first, then the
three cores (TS, Dart, Swift), then apps. CI runs the TS, Dart, and Swift test
suites plus Flutter analyze and the RN typecheck on every PR.

## Acknowledgements

- [Muesli](https://github.com/Muesli-HQ/muesli) (MIT) — local-first architecture,
  post-processing pipeline, model-catalog-as-data, JSON CLI contract.
- [OpenWispher](https://github.com/maker-or/openwispher) — provider abstraction and
  fallback policy (studied as inspiration only; no code reused — the repo has no license).
- [whisper.cpp](https://github.com/ggml-org/whisper.cpp),
  [transformers.js](https://github.com/huggingface/transformers.js),
  [OpenRouter](https://openrouter.ai) — the engines that make the portable local/cloud
  story possible.

## License

[MIT](LICENSE)
