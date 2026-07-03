# Capture contract (source of truth)

The Capture Engine turns a cleaned transcript into **structured intents**:
`Voice → Whisper → cleaned text → LLM extraction → CapturedItem[] → Inbox`.
All three cores implement exactly this. Change here first, then TS/Dart/Swift,
then apps.

## Types

```
CapturedKind = task | idea | reminder | journal | note | question | shopping | event

CapturedItem = {
  kind: CapturedKind          // unknown values coerce to "note"
  title: string               // required; items without a title are dropped
  details?: string
  due?: string                // date/time AS SPOKEN ("Jumat", "besok 15:00") — no date math
  person?: string
  project?: string
  tags: string[]              // default []
  priority?: "low" | "medium" | "high"
  mood?: string               // journal entries only
}
```

## `extractIntents(text, llm, model?) -> CapturedItem[]`

1. Sends `spec/prompts/capture.md` as the system prompt and the transcript as
   the user message, temperature 0, to an `IntentLlm`
   (`complete(system, user) -> string` — OpenRouterClient implements it, which
   also covers **local Ollama** via its `baseUrl` override).
2. Parses the reply with `parseCaptureJson` (below).
3. Empty input text returns `[]` without calling the LLM.

## `parseCaptureJson(raw) -> CapturedItem[]` (exported for tests)

Robust against sloppy LLM output:

- Strips markdown fences (```json … ```), and any prose before the first `{`
  and after the last `}`.
- `items` missing or not an array → error `invalid_response`.
- Unknown `kind` → `"note"`. Missing/empty `title` → item dropped.
- `tags` non-array → `[]`. `priority` outside low/medium/high → omitted.
- Unparseable JSON → error `invalid_response`.

## LLM client additions (all cores)

- `OpenRouterClient.complete(system, user, model?)` — generic chat call used
  by capture; **must not require an API key** (Ollama is keyless; remote
  endpoints reject on their own).
- `OpenRouterClient.translate(text, targetLanguage, model?)` — uses
  `spec/prompts/translate.md`, temperature 0.2.
- `cleanup`/`summarize` keep their existing behavior (and key requirement for
  `transcribe`, which is OpenRouter-audio-specific).

## Shared test fixtures (all three suites, fake LLM — no network)

Fixture reply A (plain):
```json
{"items":[{"kind":"task","title":"Beli makanan kucing","due":"Jumat"},{"kind":"idea","title":"Startup pet tracker","tags":["startup"]}]}
```
→ 2 items; `[0]` task "Beli makanan kucing" due "Jumat"; `[1]` idea with tags ["startup"].

Fixture reply B (fenced + prose):
````
Here you go:
```json
{"items":[{"kind":"task","title":"Beli kopi"}]}
```
````
→ 1 task "Beli kopi".

Fixture reply C: `{"items":[{"kind":"grocery","title":"Susu"},{"kind":"task","title":""}]}`
→ 1 item, kind `note`, title "Susu" (empty-title task dropped).

Fixture reply D: `not json at all` → error `invalid_response`.

`extractIntents("", llm)` → `[]`, LLM never called.
