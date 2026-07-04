# Platform guide — which app, which core, how to reuse

Yapping is **native-first**: each platform gets the toolkit that integrates best
with its OS, and everything that *can* be shared lives in one of three core
packages that implement the same `spec/provider-contract.md`.

```
                         spec/  (one behavioral contract + prompts)
          ┌────────────────────┼────────────────────┐
   packages/core (TS)   packages/yapping_core   packages/YappingCore
          │                  (Dart)                 (Swift)
   ┌──────┴──────┐              │              ┌──────┴──────┐
 apps/web   apps/mobile   apps/flutter_app   iOS target  macOS target
 (React)    (React Native) (Windows/Linux)      (apps/apple, SwiftUI)
```

| Platform | App | Language/UI | Core | Local AI path |
|---|---|---|---|---|
| **iOS** | `apps/apple` | Swift + SwiftUI | `YappingCore` | WhisperKit (roadmap adapter) |
| **macOS** | `apps/apple` | Swift + SwiftUI | `YappingCore` | local whisper server today; WhisperKit roadmap |
| **Web** | `apps/web` | React `.tsx` | `@yapping/core` | ✅ transformers.js in-browser |
| **Android** | `apps/mobile` | React Native (Expo) | `@yapping/core` | cloud today; wav-recorder + whisper.rn roadmap |
| **Windows / Linux** | `apps/flutter_app` | Flutter | `yapping_core` | ✅ whisper_ggml FFI + local server |

Two apps intentionally overlap extra platforms — the Flutter app also runs on
Android/iOS/macOS, and the RN app runs on iOS (where its whisper.rn local mode
works via a dev build). Use whichever fits; the table above is the *primary*
assignment each app is tuned for.

---

## iOS & macOS — Swift (`apps/apple` + `packages/YappingCore`)

```bash
brew install xcodegen
cd apps/apple && xcodegen generate && open Yapping.xcodeproj
# schemes: Yapping-macOS, Yapping-iOS
```

Reuse: add `YappingCore` as a local SPM dependency (`path: ../../packages/YappingCore`)
to any Swift app, then:

```swift
import YappingCore

let provider = OpenAICompatibleStt(.groq(apiKey: key))   // or Deepgram/ElevenLabs/OpenRouter/.localServer()
let result = try await transcribeWithFallback(
    TranscriptionRequest(audio: .fileURL(wavURL, fileName: "a.wav", mimeType: "audio/wav")),
    primary: provider)
let clean = try await postProcess(result.text, llm: openRouterClient)
```

Platform-specific bits you own per-app: recording (AVAudioRecorder),
Keychain, clipboard, hotkeys. `apps/apple/Shared/` shows the reference wiring.
Desktop power features (global hotkey via `RegisterEventHotKey`, CGEvent
auto-paste, notch overlay) — study `muesli-main/` (MIT) for patterns;
never copy from `openwispher-main/` (no license).

## Web — React `.tsx` (`apps/web` + `packages/core`)

```bash
npm install && npm run build -w @yapping/core
npm run dev -w yapping-web
```

Reuse in any web project:

```ts
import { OpenAICompatibleStt, OPENAI_COMPATIBLE_PRESETS, transcribeWithFallback, postProcess } from "@yapping/core";

const provider = new OpenAICompatibleStt({ ...OPENAI_COMPATIBLE_PRESETS.groq, apiKey });
const { text } = await transcribeWithFallback(
  { audio: { kind: "blob", blob, fileName: "a.webm", mimeType: "audio/webm" } },
  { primary: provider });
```

`AudioSource` takes `blob` (browser), `base64`, or `fileUri` (RN) — same core
runs in Node, browsers, and React Native. In-browser Whisper lives app-side
(`apps/web/src/localWhisper.ts`, transformers.js via CDN).

## Android — React Native (`apps/mobile` + `packages/core`)

```bash
npm install && npm run build -w @yapping/core   # repo root, once
cd apps/mobile && npm install && npx expo start
```

Reuse: same `@yapping/core` as web; recording via `expo-audio`, keys in
`expo-secure-store`, `AudioSource` kind `fileUri`. Local on-device mode uses
`whisper.rn` and needs a dev build (`npx expo run:ios`); Android local mode is
blocked on a WAV/PCM recorder (tracked in docs/roadmap.md) — cloud + BYOK
works everywhere today.

## Windows / Linux — Flutter (`apps/flutter_app` + `packages/yapping_core`)

```bash
cd apps/flutter_app && flutter pub get
flutter run -d windows   # or: -d linux, -d macos, -d android
```

Desktop extras already wired: global hotkey (`hotkey_manager`, default
Alt+Space), auto-paste (`keypress_simulator`, Cmd/Ctrl+V), keys in
`flutter_secure_storage`, on-device whisper.cpp via `whisper_ggml` (FFI, all
platforms). Reuse: depend on `yapping_core` by path and mirror
`apps/flutter_app/lib/transcriber.dart`.

---

## The Capture Engine (same API in all three cores)

```
extractIntents(cleanedText, llm)  →  CapturedItem[]   // spec/capture-contract.md
llm = OpenRouterClient(apiKey)                        // cloud
llm = OpenRouterClient(baseUrl: "http://localhost:11434/v1")  // local Ollama, keyless
```

Every app wires it the same way: transcribe → post-process → `extractIntents`
→ append to the AI Inbox (persisted locally). The `llmBaseUrl` setting in each
app switches between OpenRouter and a local model (recommendation: Qwen 3 8B
via Ollama for intent extraction).

## The Memory & Action Engine (same math, per-platform storage/OS calls)

```
embed = EmbeddingsClient(baseUrl: "http://localhost:11434/v1", model: "nomic-embed-text")
vector = embed.embed([embeddingText(item)])[0]              // spec/memory-action-contract.md
related = findRelated(vector, storedVectors, threshold: 0.6, limit: 3)
planned = planAction(item, now)                              // .reminder | .calendar | nil
```

`EmbeddingsClient` and the ranking math (`cosineSimilarity`/`findRelated`) are
identical in all three cores — same keyless-Ollama-first resolution as the
Capture Engine's LLM. What differs per app is **storage** (no shared library;
each platform's native option was the pragmatic choice) and **what happens
when the user taps an action button**:

| | Storage | Reminder/Calendar action |
|---|---|---|
| `apps/web` | IndexedDB (`memory_items`/`memory_links`) | Google Calendar URL (new tab) + `.ics` download |
| `apps/mobile` (RN) | `expo-sqlite` | Google Calendar URL via `Linking.openURL` |
| `apps/flutter_app` | `sqlite3` + `sqlite3_flutter_libs` (FFI, all platforms) | Google Calendar URL via `url_launcher` |
| `apps/apple` (Swift) | SQLite3 C API directly (no package — `import SQLite3`) | **Real EventKit** reminder/event (`ActionEngine.swift`) |

The Swift app is the only one with true native Reminders.app/Calendar.app
integration; the others use a Google Calendar prefilled-event URL, which is
portable without extra native permission plumbing. All four also offer a
plain `mailto:` open when a captured item has a `person`. Each store migrates
the flat v0.3 JSON inbox to its new schema on first open — no data loss when
upgrading.

## Adding a provider (the reuse contract in practice)

1. `spec/provider-contract.md` — add the catalog row + any new error rules.
2. `packages/core/src/providers/<name>.ts` — implement `SttProvider`, export.
3. `packages/yapping_core/lib/src/providers/<name>.dart` — same.
4. `packages/YappingCore/Sources/YappingCore/Providers/<Name>.swift` — same.
5. Add the shared fixtures to all three test suites
   (`npm test -w @yapping/core` · `dart test` · `swift test`).
6. Register it in each app's provider dropdown (4 small UI edits).

Steps 2–4 are ~80 lines each; the compilers + shared fixtures keep the three
cores honest. If you only ship on some platforms, you may skip the cores no
app of yours uses — the spec is still the single source of truth.
