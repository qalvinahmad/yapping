# Providers

All providers are **BYOK** (bring your own key). Keys are entered in each app's
Settings screen and stored on-device only.

## Speech-to-text

### OpenAI-compatible (`openai-compatible`)

One client, many backends — anything that implements `POST {baseUrl}/audio/transcriptions`
(multipart: `file`, `model`, optional `language`).

| Preset | baseUrl | Default model | Key |
|---|---|---|---|
| Groq | `https://api.groq.com/openai/v1` | `whisper-large-v3` | `gsk_...` |
| OpenAI | `https://api.openai.com/v1` | `gpt-4o-mini-transcribe` | `sk-...` |
| **Local server** | `http://127.0.0.1:8080/v1` | `whisper-1` (ignored by most local servers) | none |

Local servers that speak this protocol: `whisper.cpp` server (`whisper-server`),
[faster-whisper-server / Speaches](https://github.com/speaches-ai/speaches), LM Studio.
This is the recommended **local AI path on Windows/macOS/Linux desktop** — see
`docs/local-ai.md`.

### Deepgram (`deepgram`)

`POST https://api.deepgram.com/v1/listen?model=...&smart_format=true[&language=...]`
with the raw audio bytes as the body and `Authorization: Token <key>`.
Models: `nova-3` (default), `nova-2`, `flux` (English-only; API id `flux-general-en`).

### ElevenLabs (`elevenlabs`)

`POST https://api.elevenlabs.io/v1/speech-to-text` multipart (`file`, `model_id`,
optional `language_code`), header `xi-api-key`. Models: `scribe_v2` (default), `scribe_v1`.

### OpenRouter audio (`openrouter`)

OpenRouter has no `/audio/transcriptions` endpoint; instead, audio-capable **chat**
models accept audio as an `input_audio` content part (base64 `wav`/`mp3`):

```json
POST https://openrouter.ai/api/v1/chat/completions
{
  "model": "google/gemini-2.5-flash",
  "messages": [{
    "role": "user",
    "content": [
      { "type": "text", "text": "Transcribe this audio verbatim…" },
      { "type": "input_audio", "input_audio": { "data": "<base64>", "format": "wav" } }
    ]
  }]
}
```

Slower than a dedicated STT API but gives one key for both STT **and** LLM cleanup,
with access to many models. Good default: `google/gemini-2.5-flash`.

> ⚠️ `input_audio` format must be `wav` or `mp3`. Mobile recorders that produce
> `.m4a`/AAC should prefer WAV output when the OpenRouter provider is selected
> (both app scaffolds do this).

## Language

`language: "auto"` (default) omits the language parameter and lets the model detect.
Any ISO-639-1/BCP-47 code the provider supports may be passed through (e.g. `id` for
Indonesian, `en`, `ja`). The per-provider language catalogs from OpenWispher are kept
in `spec/provider-contract.md` as reference data.

## LLM post-processing (cleanup & summaries)

Backend: **OpenRouter** or any OpenAI-compatible `/chat/completions` endpoint — which
includes **local Ollama** (`http://localhost:11434/v1`, no key needed).

Pipeline order (from Muesli):

1. `removeFillerWords` — regex, locale-aware list, no network.
2. `applyDictionary` — user's personal replacement pairs.
3. `cleanupWithLlm` *(optional)* — grammar/punctuation polish using
   `spec/prompts/cleanup.md`; the LLM must not add or invent content.

## Fallback policy (from OpenWispher)

- Per-attempt timeout: **8 s** default, configurable.
- Retry through the user's secondary provider **only** for: timeout, HTTP 429,
  HTTP ≥ 500, network errors.
- Never retry for: missing/invalid key, empty transcription, parse errors —
  those would fail identically or mask a config problem.
