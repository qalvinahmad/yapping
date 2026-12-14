# Testing and demos

## Run everything

```bash
npm install && npm test                          # TypeScript core
npm run test:e2e                                 # web app in Chrome
npm run test:site                                # landing page + web app under /app/
(cd packages/yapping_core && dart test)          # Dart core
(cd packages/YappingCore && swift test)          # Swift core + YappingPlatform
(cd apps/flutter_app && flutter analyze --no-fatal-infos && flutter test)
(cd apps/mobile && npm install && npx tsc --noEmit)
```

`--no-fatal-infos` is there because recent Flutter versions mark the built-in Material
import as deprecated.

## What is covered

| Feature | Automated | Checked by hand on macOS 26 (M1) |
|---|---|---|
| Filler words, dictionary, spoken dates, command matching | All three cores | |
| Provider fallback and error rules | All three cores | |
| Record, transcribe, copy, history, Esc to cancel | Web e2e | macOS app |
| Clean-up, capture, memory links | Web e2e | macOS app |
| Translation, email and calendar buttons, `.ics` download | Web e2e | |
| Voice commands | Web e2e | macOS app |
| Apple Speech, on-device English | Swift; skipped if the model is missing | macOS app |
| In-browser Whisper | | Chrome |
| Status pill: all states, Cancel, Finish, stays above other apps | | macOS app |

Not verified yet:

- Cloud providers with real keys, and LLM steps with a real model. Tests use the mock server.
- macOS: recording from a physical microphone, typing into the focused app, and creating
  real Reminders or Calendar entries. Each needs a permission granted by a person.
- The iOS, Android, Windows and Linux apps on a device. iOS and the Flutter macOS app are
  built, and React Native is type-checked only.

## Mock AI server

`npm run mock-ai` starts an OpenAI-compatible server on `http://127.0.0.1:8090/v1`. Use that
address as both the server URL and the LLM endpoint in any app. Transcripts and LLM replies
are scripted in [`tools/mock-ai/server.mjs`](../tools/mock-ai/server.mjs); embeddings are
real word-count vectors, so similarity links are computed, not faked.

## Testing the macOS app without speaking

Debug builds can play a WAV file in place of the microphone:

```bash
say -o /tmp/speech.wav --data-format=LEI16@16000 "send the report tomorrow at 3 pm"
open --env YAPPING_AUDIO_FILE=/tmp/speech.wav path/to/Yapping-macOS.app
```

Start and stop as usual. The rest of the pipeline is the real one.

## Demo recordings

```bash
npm run build && node tools/demo/record-web.mjs
tools/demo/record-macos-pill.sh path/to/Yapping-macOS.app speech.wav 7.6
```

Both need `ffmpeg`. The first needs Chrome. The second also needs ImageMagick, Screen
Recording and Accessibility permission for your terminal, the mock server running, and the
app's shortcut set to ⌃⌥Space. It captures only Yapping's own windows and places them on a
plain background.
