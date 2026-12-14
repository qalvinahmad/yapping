import assert from "node:assert/strict";
import { test } from "node:test";

import {
  buildGoogleCalendarUrl,
  buildIcsEvent,
  buildMailtoUrl,
  planAction,
} from "../actions.js";
import { resolveSpokenDate } from "../dates.js";
import { cosineSimilarity, findRelated } from "../memory.js";

// Shared fixtures from spec/memory-action-contract.md.
// now = 2026-07-03T10:00 local, a Friday.
const NOW = new Date(2026, 6, 3, 10, 0, 0);

test("cosine similarity basics", () => {
  assert.equal(cosineSimilarity([1, 0], [1, 0]), 1);
  assert.equal(cosineSimilarity([1, 0], [0, 1]), 0);
  assert.equal(cosineSimilarity([1, 0], []), 0);
});

test("findRelated ranks above threshold and limits", () => {
  const related = findRelated(
    [1, 0, 0],
    [
      { id: "a", vector: [1, 0, 0] },
      { id: "b", vector: [0.8, 0.6, 0] },
      { id: "c", vector: [0, 1, 0] },
    ],
    { threshold: 0.6, limit: 3 },
  );
  assert.deepEqual(
    related.map((r) => r.id),
    ["a", "b"],
  );
  assert.ok(Math.abs((related[0]?.score ?? 0) - 1) < 1e-9);
  assert.ok(Math.abs((related[1]?.score ?? 0) - 0.8) < 1e-9);
});

test("resolveSpokenDate: besok", () => {
  const resolved = resolveSpokenDate("besok", NOW);
  assert.equal(resolved?.date.getDate(), 4);
  assert.equal(resolved?.hasTime, false);
});

test("resolveSpokenDate: Jumat is next Friday, not today", () => {
  const resolved = resolveSpokenDate("Jumat", NOW);
  assert.equal(resolved?.date.getDate(), 10);
});

test("resolveSpokenDate: tomorrow 15:00", () => {
  const resolved = resolveSpokenDate("tomorrow 15:00", NOW);
  assert.equal(resolved?.date.getDate(), 4);
  assert.equal(resolved?.date.getHours(), 15);
  assert.equal(resolved?.hasTime, true);
});

test("resolveSpokenDate: jam 3 sore", () => {
  const resolved = resolveSpokenDate("jam 3 sore", NOW);
  assert.equal(resolved?.date.getDate(), 3);
  assert.equal(resolved?.date.getHours(), 15);
  assert.equal(resolved?.hasTime, true);
});

test("resolveSpokenDate: unparseable returns null", () => {
  assert.equal(resolveSpokenDate("kapan-kapan", NOW), null);
});

test("planAction: task with due besok becomes reminder tomorrow", () => {
  const action = planAction(
    { kind: "task", title: "Beli makanan kucing", due: "besok", tags: [] },
    NOW,
  );
  assert.equal(action?.type, "reminder");
  assert.equal(action?.start.getDate(), 4);
});

test("planAction: idea has no action", () => {
  assert.equal(planAction({ kind: "idea", title: "Pet tracker", tags: [] }, NOW), null);
});

test("planAction: no due defaults to tomorrow 09:00", () => {
  const action = planAction({ kind: "reminder", title: "X", tags: [] }, NOW);
  assert.equal(action?.start.getDate(), 4);
  assert.equal(action?.start.getHours(), 9);
});

test("google calendar url fixture", () => {
  const url = buildGoogleCalendarUrl("Standup", new Date(2026, 6, 4, 15, 0, 0), true);
  assert.ok(url.includes("text=Standup"));
  assert.ok(url.includes("dates=20260704T150000%2F20260704T160000") ||
    url.includes("dates=20260704T150000/20260704T160000"));
});

test("mailto url fixture", () => {
  assert.equal(
    buildMailtoUrl("Proposal AI", "Halo Pak Budi"),
    "mailto:?subject=Proposal%20AI&body=Halo%20Pak%20Budi",
  );
});

test("ics event is deterministic and CRLF-terminated", () => {
  const ics = buildIcsEvent(
    "Standup",
    new Date(2026, 6, 4, 15, 0, 0),
    true,
    "uid-1",
    new Date(2026, 6, 3, 10, 0, 0),
  );
  assert.ok(ics.startsWith("BEGIN:VCALENDAR\r\n"));
  assert.ok(ics.includes("DTSTART:20260704T150000\r\n"));
  assert.ok(ics.includes("DTEND:20260704T160000\r\n"));
  assert.ok(ics.includes("SUMMARY:Standup\r\n"));
  assert.ok(ics.endsWith("END:VCALENDAR\r\n"));
});

test("spoken time periods", () => {
  const now = new Date(2026, 6, 3, 10);
  const cases: [string, number, number, number][] = [
    ["jam 3 siang", 3, 15, 0],
    ["jam 3.30 sore", 3, 15, 30],
    ["jam setengah 4 sore", 3, 15, 30],
    ["jam 2 malam", 3, 2, 0],
    ["jam 12 malam", 4, 0, 0],
    ["3:30 pm", 3, 15, 30],
    ["pukul 15.00", 3, 15, 0],
  ];
  for (const [phrase, day, hours, minutes] of cases) {
    const resolved = resolveSpokenDate(phrase, now);
    assert.deepEqual(resolved?.date, new Date(2026, 6, day, hours, minutes), phrase);
    assert.equal(resolved?.hasTime, true, phrase);
  }
});
