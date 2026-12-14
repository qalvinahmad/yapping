# Voice Commands contract (source of truth)

Explicit voice commands: a small, deterministic (non-LLM) layer that runs on
the **raw transcription text**, before post-processing/Capture. Opt-in via a
`commandsEnabled` setting (default off) — a plain sentence that happens to
start with a trigger word ("Cari tahu nanti...") would otherwise misfire, so
apps must gate this behind explicit user consent, matching every other
optional pipeline stage (`llmCleanup`, `captureEnabled`, `translateEnabled`).

## Why raw text, not cleaned text

Commands run on the STT output straight from the provider, before fillers/
dictionary/LLM cleanup and before Capture. This avoids double-processing
concerns (postProcess() is not idempotent-by-contract) and keeps the command
layer fast and free (no LLM call needed to detect a command).

## Types

```
VoiceCommand =
  | { type: "add_task", title: string }
  | { type: "search", query: string }
  | { type: "summarize" }
```

## `matchVoiceCommand(text: string) -> VoiceCommand | null`

Case-insensitive, trimmed input. Trailing punctuation (`. , ! ? … 。`) is
stripped first: speech engines return "Summarize." and "Search for flutter.".
Checked in this order (first match wins):

1. **add_task** — `^(?:tambah|buat|bikin)\s+tugas\b[:,.\-]?\s*(.+)$` or
   `^add\s+(?:a\s+)?task\b[:,.\-]?\s*(.+)$` → `{type:"add_task", title: trim(group)}`.
   Empty/whitespace-only title after trimming → no match (falls through).
2. **search** — `^(?:cari|carikan)(?:\s+catatan)?\b[:,.\-]?\s*(.+)$` or
   `^search[:,.]?\s+(?:for\s+)?(.+)$` → `{type:"search", query: trim(group)}`.
   Empty query → no match.
3. **summarize** — `^(?:ringkas|rangkum)(?:\s+.*)?$` or `^summarize(?:\s+.*)?$`
   → `{type:"summarize"}` (trailing words like "dokumen ini" / "this" are
   ignored — there is no document-open concept in Yapping; summarize always
   means "summarize my recent dictations").
4. No pattern matches → `null` (treat as normal dictation).

## App-side execution (not shared — touches each app's store/UI)

- **add_task**: build `CapturedItem(kind: "task", title)` directly (no LLM
  call) and save it the same way a captured item is saved (through the
  Memory Engine's `addCapturedItems` when Memory is on, otherwise a plain
  Inbox insert).
- **search**: filter existing Inbox items where `title` or `details`
  case-insensitively contains `query`; show as a dismissible filtered view
  with a result count and a "Clear search" action.
- **summarize**: concatenate the text of the last 5 History entries
  (newest first, newest-first order preserved in the prompt) and call
  `OpenRouterClient.summarize()` (shipped in v0.3); display the result in a
  dismissible card. Best-effort — a failure surfaces as an error message,
  never crashes the app.

## Shared test fixtures (case-insensitive; id + en)

- `"tambah tugas beli kopi"` → `add_task`, title `"beli kopi"`
- `"add task buy coffee"` → `add_task`, title `"buy coffee"`
- `"Tambah Tugas: beli kopi"` → `add_task`, title `"beli kopi"` (colon + case)
- `"cari catatan flutter"` → `search`, query `"flutter"`
- `"search for flutter notes"` → `search`, query `"flutter notes"`
- `"Search for pet tracker."` → `search`, query `"pet tracker"` (STT punctuation)
- `"Add task, buy coffee."` → `add_task`, title `"buy coffee"`
- `"Add a task. Buy coffee."` → `add_task`, title `"Buy coffee"`
- `"Ringkas."` → `summarize`
- `"ringkas dokumen ini"` → `summarize`
- `"summarize this"` → `summarize`
- `"besok beli kopi"` → `null` (normal dictation, no trigger word)
- `"tambah tugas"` (no title) → `null` (empty title after trigger)
- `""` / whitespace-only → `null`
