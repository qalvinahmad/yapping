import assert from "node:assert/strict";
import { test } from "node:test";

import { extractIntents, parseCaptureJson, type IntentLlm } from "../capture.js";
import { TranscriptionError } from "../types.js";

// Shared fixtures from spec/capture-contract.md — must match Dart and Swift suites.

const FIXTURE_A =
  '{"items":[{"kind":"task","title":"Beli makanan kucing","due":"Jumat"},' +
  '{"kind":"idea","title":"Startup pet tracker","tags":["startup"]}]}';

const FIXTURE_B =
  'Here you go:\n```json\n{"items":[{"kind":"task","title":"Beli kopi"}]}\n```';

const FIXTURE_C =
  '{"items":[{"kind":"grocery","title":"Susu"},{"kind":"task","title":""}]}';

test("fixture A: plain JSON with two items", () => {
  const items = parseCaptureJson(FIXTURE_A);
  assert.equal(items.length, 2);
  assert.equal(items[0]?.kind, "task");
  assert.equal(items[0]?.title, "Beli makanan kucing");
  assert.equal(items[0]?.due, "Jumat");
  assert.equal(items[1]?.kind, "idea");
  assert.deepEqual(items[1]?.tags, ["startup"]);
});

test("fixture B: markdown fences and prose are stripped", () => {
  const items = parseCaptureJson(FIXTURE_B);
  assert.equal(items.length, 1);
  assert.equal(items[0]?.kind, "task");
  assert.equal(items[0]?.title, "Beli kopi");
});

test("fixture C: unknown kind coerces to note, empty title dropped", () => {
  const items = parseCaptureJson(FIXTURE_C);
  assert.equal(items.length, 1);
  assert.equal(items[0]?.kind, "note");
  assert.equal(items[0]?.title, "Susu");
});

test("fixture D: non-JSON reply throws invalid_response", () => {
  assert.throws(
    () => parseCaptureJson("not json at all"),
    (error: TranscriptionError) => error.code === "invalid_response",
  );
});

test("missing items array throws invalid_response", () => {
  assert.throws(
    () => parseCaptureJson('{"foo": 1}'),
    (error: TranscriptionError) => error.code === "invalid_response",
  );
});

test("invalid priority omitted, tags default to []", () => {
  const items = parseCaptureJson(
    '{"items":[{"kind":"task","title":"X","priority":"urgent","tags":"nope"}]}',
  );
  assert.equal(items[0]?.priority, undefined);
  assert.deepEqual(items[0]?.tags, []);
});

test("extractIntents skips the LLM for empty text", async () => {
  let called = false;
  const llm: IntentLlm = {
    async complete() {
      called = true;
      return FIXTURE_A;
    },
  };
  assert.deepEqual(await extractIntents("   ", llm), []);
  assert.equal(called, false);
});

test("extractIntents sends transcript and parses reply", async () => {
  const seen: string[] = [];
  const llm: IntentLlm = {
    async complete(_system, user) {
      seen.push(user);
      return FIXTURE_A;
    },
  };
  const items = await extractIntents("besok beli makanan kucing", llm);
  assert.equal(items.length, 2);
  assert.deepEqual(seen, ["besok beli makanan kucing"]);
});
