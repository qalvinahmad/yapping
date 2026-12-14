# Memory & Action contract (source of truth)

v0.5 layer: `CapturedItem → embedding → memory store → auto-link → actions`.
All three cores implement exactly this; apps own only storage I/O and the
final platform call (EventKit / URL open).

## Embeddings

`EmbeddingsClient { baseUrl, apiKey?, model }` →
`POST {baseUrl}/embeddings {model, input: string[]}` →
`data[].embedding: number[]` (order preserved). Keyless allowed (Ollama).

Presets: Ollama `http://localhost:11434/v1` + `nomic-embed-text`;
OpenAI `https://api.openai.com/v1` + `text-embedding-3-small`.

Text embedded for an item: `"{title}. {details ?? ""}"` trimmed
(`embeddingText(item)`).

## Vector math (pure)

- `cosineSimilarity(a, b)` — 0 when either norm is 0 or lengths differ.
- `findRelated(vector, candidates: {id, vector}[], {threshold=0.6, limit=3})`
  → `{id, score}[]` sorted by score desc, score ≥ threshold, self excluded by
  the caller (candidates must not contain the new item).

## Spoken-date resolution (pure)

`resolveSpokenDate(due, now)` → `{date, hasTime}` or null. Rules
(case-insensitive, id + en, first match wins):

- "hari ini" / "today" → now's date
- "besok" / "tomorrow" → +1 day
- "lusa" → +2 days
- "minggu depan" / "next week" → +7 days
- Weekday names (senin…minggu incl. "jumat"; monday…sunday) → **next**
  occurrence strictly after today (same weekday ⇒ +7)
- Time part: "jam|pukul [setengah] H(.MM)? [pagi|siang|sore|malam]" (id),
  "HH:MM [period|am|pm]", "at H(am|pm)" / "Ham/pm" (en) → sets hasTime.
  Period: pagi/am keep (12 ⇒ 0); siang adds 12 below 7; sore/pm add 12 below 12;
  malam adds 12 for 5–11, keeps 1–4 (small hours), and 12 ⇒ midnight at the END
  of that day. "setengah H" = half an hour before H
- Date defaults to today when only a time is found
- No match → null (apps fall back to tomorrow 09:00 for reminders)

## Action planner (pure)

`planAction(item, now)` → `{type: "reminder"|"calendar", title, start, hasTime}` | null

- kind task | reminder → `reminder`; start = resolved due, else tomorrow 09:00
- kind event → `calendar`; start = resolved due, else tomorrow 09:00
- other kinds → null (email is always available separately)

## Builders (pure, shared fixtures)

- `buildGoogleCalendarUrl(title, start, hasTime, details?)` —
  `https://calendar.google.com/calendar/render?action=TEMPLATE&text=…&dates=A/B`
  where A/B are `YYYYMMDDTHHMMSS` local (B = start+1h) with time, or
  `YYYYMMDD`/`YYYYMMDD+1d` all-day without.
- `buildMailtoUrl(subject, body)` — `mailto:?subject=…&body=…`
  (URL-escaped; spaces `%20`).
- `buildIcsEvent(title, start, hasTime, uid, stamp, details?)` — minimal
  VCALENDAR/VEVENT, CRLF line endings, DTSTART/DTEND (+1h or +1 day all-day),
  fixed PRODID `-//Yapping//EN`.

## Memory store (per app, same schema)

Table/objectStore `memory_items`: id (pk), json (CapturedItem), done, createdAt,
vector (JSON array, nullable). Table `memory_links`: itemA, itemB, score —
undirected, written once per new item after `findRelated`.
Backends: sqlite3 (Flutter), expo-sqlite (RN), IndexedDB (web), SQLite3 C API
(Swift). Each migrates the old v0.3 JSON inbox on first open.

## Shared test fixtures (now = 2026-07-03T10:00, a Friday)

- cosine([1,0],[1,0]) = 1; cosine([1,0],[0,1]) = 0; cosine([1,0],[]) = 0
- findRelated([1,0,0], {a:[1,0,0], b:[0.8,0.6,0], c:[0,1,0]}, thr .6, lim 3)
  → a (1.0) then b (0.8); c excluded
- "besok" → 2026-07-04, no time
- "Jumat" → 2026-07-10 (next Friday, not today)
- "tomorrow 15:00" → 2026-07-04 15:00, hasTime
- "jam 3 sore" → 2026-07-03 15:00, hasTime
- "jam 3 siang" → 15:00; "jam 3.30 sore" → 15:30; "jam setengah 4 sore" → 15:30;
  "jam 2 malam" → 02:00; "jam 12 malam" → 2026-07-04 00:00; "3:30 pm" → 15:30
- "kapan-kapan" → null
- planAction(task, due "besok") → reminder 2026-07-04
- planAction(idea) → null
- gcal URL for "Standup", 2026-07-04 15:00 hasTime →
  `…&text=Standup&dates=20260704T150000/20260704T160000`
- mailto("Proposal AI", "Halo Pak Budi") →
  `mailto:?subject=Proposal%20AI&body=Halo%20Pak%20Budi`
