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

Yapping is a WisprFlow/SuperWhisper-style dictation tool, rebuilt as an open,
portable monorepo: record speech → transcribe (on-device AI or a cloud provider)
→ clean it up → copy/paste it wherever you're typing.

It was designed by studying two excellent macOS-native apps —
[Muesli](https://github.com/Muesli-HQ/muesli) (MIT, local-first) and
[OpenWispher](https://github.com/maker-or/openwispher) (cloud STT) — and
re-expressing their best ideas as a platform-neutral spec implemented in
TypeScript and Dart. See [docs/reference-muesli.md](docs/reference-muesli.md) and
[docs/reference-openwispher.md](docs/reference-openwispher.md).

## Ecosystem coverage

| Platform | App | Local AI | Cloud STT |
|---|---|---|---|
| Android | `apps/flutter_app` **and** `apps/mobile` (React Native) | whisper.cpp (roadmap adapter) | ✅ |
| iOS | `apps/flutter_app` **and** `apps/mobile` | whisper.cpp (roadmap adapter) | ✅ |
| Web | `apps/web` (React + Vite) | ✅ transformers.js in-browser | ✅ |
| Windows | `apps/flutter_app` | ✅ local whisper server | ✅ |
| macOS | `apps/flutter_app` | ✅ local whisper server | ✅ |

**Cloud providers (BYOK):** Groq (Whisper), Deepgram, ElevenLabs, OpenRouter
(audio-capable chat models), any OpenAI-compatible endpoint.
**Local AI:** transformers.js on web; whisper.cpp / faster-whisper server on desktop;
whisper.cpp bindings on mobile (roadmap). **Post-processing:** filler-word removal,
personal dictionary, optional LLM cleanup via OpenRouter or local Ollama.

## Repository layout

```
yapping/
├── spec/                    # ⭐ source of truth: provider contract + shared prompts
├── packages/
│   ├── core/                # @yapping/core — TypeScript (web, React Native, Node)
│   └── yapping_core/        # Dart mirror (Flutter)
├── apps/
│   ├── web/                 # React + Vite (Web)
│   ├── mobile/              # Expo React Native (Android, iOS)
│   └── flutter_app/         # Flutter (Android, iOS, Windows, macOS)
├── docs/                    # architecture, providers, local AI, reference-repo analyses
├── muesli-main/             # reference repo (MIT) — not part of the Yapping source tree
└── openwispher-main/        # reference repo (NO LICENSE — do not copy code from it)
```

The two `*-main/` folders are vendored reference material and are excluded from git
(see `.gitignore`) — clone them from upstream if you want them.

## Quick start

### Web

```bash
npm install
npm run build -w @yapping/core
npm run dev -w yapping-web        # http://localhost:5173
```

Pick **Local (in-browser)** for zero-key on-device Whisper, or enter a Groq /
Deepgram / ElevenLabs / OpenRouter key in Settings.

### Flutter (Android, iOS, Windows, macOS)

```bash
cd apps/flutter_app
flutter pub get
flutter run                        # pick a device: android / ios / macos / windows
```

### React Native (Android, iOS)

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

More: [docs/local-ai.md](docs/local-ai.md) · [docs/providers.md](docs/providers.md) ·
[docs/architecture.md](docs/architecture.md) · [docs/roadmap.md](docs/roadmap.md)

## Security

- **BYOK only.** API keys live on your device, entered by you, sent only to the
  provider you chose. Nothing is bundled, proxied, or logged.
- No analytics, no telemetry.
- Local modes (web transformers.js, desktop whisper server, Ollama cleanup) work
  fully offline after the first model download.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). The golden rule: `spec/` first, then both
cores, then apps. CI runs the TS tests, Dart tests, and Flutter analyze on every PR.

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
