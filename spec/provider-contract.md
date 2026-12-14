# Provider contract (source of truth)

Both cores (`packages/core` TS, `packages/yapping_core` Dart) implement exactly this.
If you change behavior, change it **here first**, then in both cores, then in tests.

## Types

```
AudioSource   = bytes (+ fileName, mimeType) | fileUri (RN/Flutter) | base64
TranscriptionRequest  = { audio, model?, language? ("auto" | code), prompt? }
TranscriptionResult   = { text, providerId, model, elapsedMs }
SttProvider           = { id, displayName, isConfigured(), transcribe(request) }
```

## Errors

`TranscriptionError { code, statusCode?, message }` with codes:

| code | shouldTryFallback |
|---|---|
| `timeout` | **yes** |
| `network` | **yes** |
| `api` with statusCode 429 or ≥500 | **yes** |
| `api` other status | no |
| `missing_api_key` | no |
| `empty_transcription` | no |
| `invalid_response` | no |

## Fallback orchestration

```
transcribeWithFallback(primary, secondary?, timeoutMs = 8000):
  try primary with per-attempt timeout
  if error.shouldTryFallback and secondary configured:
      try secondary with same timeout
  else: rethrow
```

8 s suits short cloud dictations. Apps should pass a longer timeout for
on-device/local engines and long recordings (recommended: `max(8, 8 + audio seconds)`).

## Provider catalog

| id | endpoint | auth | audio transport | default model |
|---|---|---|---|---|
| `openai-compatible` | `{baseUrl}/audio/transcriptions` | `Authorization: Bearer` (optional for localhost) | multipart `file` | preset-dependent |
| `deepgram` | `https://api.deepgram.com/v1/listen?model=&smart_format=true[&language=]` | `Authorization: Token` | raw bytes body | `nova-3` |
| `elevenlabs` | `https://api.elevenlabs.io/v1/speech-to-text` | `xi-api-key` header | multipart `file` + `model_id` | `scribe_v2` |
| `openrouter` | `https://openrouter.ai/api/v1/chat/completions` | `Authorization: Bearer` | `input_audio` base64 (wav/mp3 only) | `google/gemini-2.5-flash` |

OpenAI-compatible presets: Groq (`https://api.groq.com/openai/v1`, `whisper-large-v3`),
OpenAI (`https://api.openai.com/v1`, `gpt-4o-mini-transcribe`),
Local (`http://127.0.0.1:8080/v1`, `whisper-1`, no key required).

Deepgram model-id mapping: UI id `flux` → API id `flux-general-en`.

`language == "auto"` ⇒ omit the language parameter entirely.

## Post-processing pipeline (order is fixed)

1. `removeFillerWords(text, extraFillers?)` — strips standalone `uh, uhh, um, umm,
   er, err, hmm, mmm, ehm, emm, eee` (case-insensitive, word-boundary, commas/spaces collapsed).
2. `applyDictionary(text, rules)` — rules are `{from, to}` pairs, whole-word,
   case-insensitive match, first-match-wins, replacement preserves given casing.
3. `cleanupWithLlm(text, llmClient)` *(optional)* — uses `spec/prompts/cleanup.md`,
   temperature 0.2, must return plain text with no preamble. Best-effort: on an
   error or an empty reply, return the text from step 2 — never lose a dictation.

## Shared test fixtures

Both test suites must pass:

- `removeFillerWords("um, I think, uh, this works, hmm")` → `"I think, this works"`
- `applyDictionary("send to jon", [{from:"jon", to:"John"}])` → `"send to John"`
- error `api/429` → fallback used; error `api/401` → no fallback, error surfaces
- primary slower than `timeoutMs` → fallback result returned
