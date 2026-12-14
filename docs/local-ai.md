# Local AI (on-device transcription)

Muesli proves local-first dictation works — but its CoreML/Neural-Engine stack is
Apple-only. Yapping's local story is portable, with a different "best path" per
ecosystem. All local paths share the same `SttProvider` contract, so switching
local ↔ cloud is a settings toggle, not a code path.

## Per-ecosystem local paths

### Web — transformers.js (shipped, built in)

`apps/web` runs Whisper **in the browser** via
[`@huggingface/transformers`](https://github.com/huggingface/transformers.js)
(WebGPU when available, WASM fallback). Loaded lazily from CDN on first use;
the model (`onnx-community/whisper-base`, ~80 MB quantized) is cached by the
browser afterwards. No server, no key, audio never leaves the tab.

Trade-offs: first-load download; WebGPU needed for good speed; quality below
whisper-large. Fine for dictation-length clips.

### Windows / macOS / Linux desktop — local OpenAI-compatible server (shipped)

Run any local Whisper server and point the built-in **Local server** preset at it:

```bash
# whisper.cpp (all platforms, tiny binary)
whisper-server -m models/ggml-base.bin --port 8080
# → baseUrl http://127.0.0.1:8080/v1  (whisper.cpp exposes /inference and an OAI route)

# or Speaches / faster-whisper-server (GPU, Docker)
docker run -p 8000:8000 ghcr.io/speaches-ai/speaches:latest
# → baseUrl http://127.0.0.1:8000/v1
```

The Flutter desktop app treats this exactly like Groq — same client, different baseUrl,
no API key. This is deliberately the *simplest possible* portable local path.

### Flutter (all platforms) — whisper.cpp via FFI (shipped)

`apps/flutter_app` ships a **Local (on-device Whisper)** provider built on
[`whisper_ggml`](https://pub.dev/packages/whisper_ggml) — whisper.cpp compiled as an
FFI plugin for Android, iOS, macOS, Windows, and Linux. Pick tiny/base/small in
Settings; the ggml model auto-downloads from HuggingFace on first use.
Implementation: `apps/flutter_app/lib/local_whisper.dart` (~70 lines around the
shared `SttProvider` contract).

### iOS (React Native) — whisper.rn (shipped, dev build)

`apps/mobile` ships a **Local** provider on
[`whisper.rn`](https://github.com/mybigday/whisper.rn) (whisper.cpp bindings).
Needs an Expo dev build (`npx expo run:ios`), not Expo Go. iOS records WAV via
LINEARPCM; **Android is blocked** on a WAV/PCM recorder (expo-audio's
MediaRecorder can't produce WAV) — tracked in the roadmap. On Android use a
cloud provider or the Flutter app.

### iOS / macOS (Swift) — Apple Speech (shipped)

The default provider in `apps/apple`; needs no key. On macOS/iOS 26+ it runs on-device
for every language whose model is installed. Otherwise it falls back to
`SFSpeechRecognizer`, which **sends audio to Apple** for languages without on-device
support. Implementation: `YappingPlatform/AppleSpeechStt.swift`.

For guaranteed local processing on macOS, use the **Local server** preset above.
[WhisperKit](https://github.com/argmaxinc/WhisperKit) remains a roadmap adapter.

### LLM cleanup, locally

Any of the desktop paths can also run the *text* post-processing locally via
**Ollama** (`http://localhost:11434/v1`) — the cleanup client is OpenAI-compatible,
so no extra code. Muesli does the same thing with its Qwen3 GGUF post-processor;
we get it for free via the endpoint abstraction.

## Model size guidance (whisper.cpp GGUF)

| Model | Size | Use |
|---|---|---|
| `ggml-tiny` | ~75 MB | mobile default, English-leaning |
| `ggml-base` | ~142 MB | good mobile/web balance, multilingual incl. Indonesian |
| `ggml-small` | ~466 MB | desktop default |
| `ggml-large-v3-turbo` | ~1.6 GB | desktop, best quality/speed ratio |

Indonesian dictation works best from `base` upward; `small`+ recommended.
