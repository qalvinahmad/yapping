<p align="center"><img src="assets/icon/icon.svg" width="96" alt="" /></p>

<h1 align="center">Yapping</h1>

<p align="center">
  <strong>Speak anywhere. Get clean text, tasks and reminders back.</strong><br>
  Open-source dictation for six platforms, on local AI or your own API key.
</p>

<p align="center">
  <a href="https://qalvinahmad.github.io/yapping/"><strong>Website</strong></a> ·
  <a href="https://qalvinahmad.github.io/yapping/app/"><strong>Try it in your browser</strong></a> ·
  <a href="CONTRIBUTING.md"><strong>Contribute</strong></a>
</p>

<p align="center">
  <a href="https://qalvinahmad.github.io/yapping/"><img src="apps/landing/public/og.jpg" width="760" alt="The Yapping website: a person talking on a hillside at sunset, with a rainbow ribbon behind them" /></a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/platforms-macOS%20%7C%20iOS%20%7C%20Android%20%7C%20Web%20%7C%20Windows%20%7C%20Linux-5a5fcf" alt="Platforms: macOS, iOS, Android, Web, Windows, Linux" />
  <img src="https://img.shields.io/badge/cores-TypeScript%20%7C%20Dart%20%7C%20Swift-24252d" alt="Cores: TypeScript, Dart, Swift" />
  <img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT License" />
</p>

<p align="center">
  <img src="docs/media/macos-pill.gif" width="760" alt="macOS app: the floating pill shows a live waveform while recording, then Transcribing, then Copied with two items sent to the AI Inbox" />
</p>

Press a shortcut in any app and talk. Yapping transcribes your speech, removes the
"um"s, and puts the text on your clipboard. Turn on AI Capture and it also
understands what you said: *"send the report to Sarah tomorrow at 3 pm, and I have an
idea for a pet tracker"* becomes a task with a due date plus a separate idea.

It handles mixed Indonesian and English, including spoken times such as
"besok jam setengah 4 sore".

## Features

| | |
|---|---|
| **Floating status pill** (macOS) | Waveform, timer, Cancel and Finish on top of any app, without stealing focus |
| **Global shortcut** (macOS, Windows, Linux) | Tap to start and stop. On macOS you can also hold to talk, and Esc cancels |
| **Local or cloud speech-to-text** | Apple Speech, in-browser Whisper, whisper.cpp, Groq, OpenAI, Deepgram, ElevenLabs, OpenRouter |
| **Clean-up** | Removes filler words, with an optional LLM polish; personal dictionary on iOS and macOS |
| **AI Capture → Inbox** | Splits speech into tasks, ideas, reminders, events, notes and more |
| **Memory** | Links new items to related older ones using embeddings |
| **Actions** | Turns spoken dates into reminders, calendar events and email drafts |
| **Instant translation** | Copies the translation and keeps the original next to it |
| **Voice commands** | "tambah tugas…", "cari…", "ringkas", or "add task…", "search for…", "summarize" |

### Preview

<p align="center">
  <img src="docs/media/web-demo.gif" width="560" alt="Web app: dictating, translating, capturing items to the inbox, linking related items and searching by voice" />
</p>

| Capture and translate | Memory links related items |
|---|---|
| <img src="docs/media/web-capture.png" alt="A dictation translated to Indonesian, with a task and an idea in the inbox" /> | <img src="docs/media/web-memory.png" alt="A new event linked to the earlier pet tracker idea" /> |
| **Search by voice** | **macOS settings** |
| <img src="docs/media/web-command.png" alt="Inbox filtered by the voice command: search for pet tracker" /> | <img src="docs/media/macos-settings.png" alt="macOS settings window" /> |

<sub>These are recordings of the real apps. No API key was used: LLM replies come from a
[scripted mock server](tools/mock-ai/server.mjs), and so do the web transcripts. The macOS
transcript is real on-device Apple Speech, fed a synthesized voice.
[How they are recorded](docs/testing.md#demo-recordings).</sub>

## Try it in two minutes

The quickest way is the [hosted web app](https://qalvinahmad.github.io/yapping/app/). To run it yourself you need Node 22.23
or newer, and no API key.

```bash
npm install
npm run build
npm run dev -w yapping-web        # http://localhost:5173
```

The default provider runs Whisper inside your browser. The first dictation downloads the
model; after that it is cached.

To try Capture, Memory, translation and voice commands without a key, run
`npm run mock-ai` in a second terminal. In Settings choose **Local server**, then set both
the server URL and the LLM endpoint to `http://127.0.0.1:8090/v1`. The replies are
scripted, so what you say does not matter.

<details>
<summary><b>macOS and iOS</b> (Swift)</summary>

```bash
brew install xcodegen
cd apps/apple && xcodegen generate && open Yapping.xcodeproj
```

Run the `Yapping-macOS` or `Yapping-iOS` scheme. On macOS, press **⌥Space** in any app.
If the pill does not appear, see [troubleshooting](apps/apple/README.md#troubleshooting).
</details>

<details>
<summary><b>Windows and Linux</b> (Flutter)</summary>

```bash
cd apps/flutter_app
flutter pub get
flutter run -d windows            # or linux, macos, android
```
</details>

<details>
<summary><b>Android</b> (React Native)</summary>

```bash
npm install && npm run build -w @yapping/core
cd apps/mobile && npm install && npx expo start
```
</details>

## How it works

Each platform has a native app. The logic they share is written down once in
[`spec/`](spec/) and implemented three times, and all three test suites assert the same
fixtures so the versions cannot drift apart.

```mermaid
flowchart LR
  mic[Microphone] --> stt[Speech-to-text]
  stt --> cmd{Voice command?}
  cmd -- yes --> run[Add task, search or summarize]
  cmd -- no --> clean[Clean-up]
  clean --> out[Clipboard or focused app]
  clean --> cap[AI Capture]
  cap --> inbox[(AI Inbox)]
  inbox --> mem[Memory links]
  inbox --> act[Reminder, calendar, email]
```

| Platform | App | Core | Local speech-to-text |
|---|---|---|---|
| macOS, iOS | [`apps/apple`](apps/apple), SwiftUI | [`YappingCore`](packages/YappingCore), Swift | Apple Speech, local server |
| Web | [`apps/web`](apps/web), React | [`@yapping/core`](packages/core), TypeScript | Whisper in the browser |
| Android | [`apps/mobile`](apps/mobile), React Native | [`@yapping/core`](packages/core), TypeScript | Cloud only for now |
| Windows, Linux | [`apps/flutter_app`](apps/flutter_app), Flutter | [`yapping_core`](packages/yapping_core), Dart | whisper.cpp, local server |

The [website](apps/landing) is built with Astro; its ribbon is a small WebGL shader.

### Decisions worth a look

- **Three cores instead of one shared binary.** Each core is under 1,500 lines of
  HTTP and text handling; a native library bridge would cost more than it saves.
  [Reasoning](docs/architecture.md#why-three-cores-instead-of-one)
- **A dictation is never lost.** If an LLM step fails, you still get the text from the step before it.
- **The pill never takes focus.** It is a non-activating panel, so the app you were typing in
  stays active. [Code](apps/apple/Shared/StatusPill.swift)
- **Dates are computed, not guessed.** The LLM only quotes what you said ("besok jam 3 sore");
  tested code turns it into a date. [Contract](spec/memory-action-contract.md)

## Tests

| Suite | Tests | Command |
|---|---|---|
| TypeScript core | 55 | `npm test` |
| Dart core | 52 | `cd packages/yapping_core && dart test` |
| Swift core and platform | 56 | `cd packages/YappingCore && swift test` |
| Web end-to-end, real Chrome | 8 | `npm run test:e2e` |
| Website, real Chrome | 7 | `npm run test:site` |
| Flutter app | 2 | `cd apps/flutter_app && flutter test` |

CI runs these on every pull request, builds the macOS app and type-checks the React Native
app. [What is covered, and what is not](docs/testing.md).

## Privacy

Your keys stay on your device and go only to the provider you pick. There is no
analytics, and no Yapping server ever receives your recordings. On the web, keys sit in the browser's `localStorage`,
because browsers have no system keychain.

With in-browser Whisper, whisper.cpp or a local server, audio stays on your machine.
Apple Speech runs on-device when the language model is installed; otherwise Apple
processes the audio.

## Documentation

[Architecture](docs/architecture.md) ·
[Platform guide](docs/platform-guide.md) ·
[Providers](docs/providers.md) ·
[Local AI](docs/local-ai.md) ·
[Testing and demos](docs/testing.md) ·
[Roadmap](docs/roadmap.md) ·
[Contributing](CONTRIBUTING.md)

- [Changelog](CHANGELOG.md): what changed and when

## Tech stack

TypeScript · React · React Native · Flutter · Dart · Swift · SwiftUI · Astro · Whisper · whisper.cpp

## Credits

The design draws on two macOS apps: [Muesli](https://github.com/Muesli-HQ/muesli) (MIT) for
the local-first pipeline, and [OpenWispher](https://github.com/maker-or/openwispher) for the
provider fallback policy (ideas only, no code). Local speech-to-text runs on
[whisper.cpp](https://github.com/ggml-org/whisper.cpp) and
[transformers.js](https://github.com/huggingface/transformers.js).

## Contributing

Contributions are welcome, also if you only know one of the languages here. Start with the
[contributing guide](CONTRIBUTING.md). Please follow the [code of conduct](CODE_OF_CONDUCT.md)
and report security problems [privately](SECURITY.md).

[MIT](LICENSE) © 2026 Alvin Ahmad

[Watch the demo video](assets/demo.mp4)
