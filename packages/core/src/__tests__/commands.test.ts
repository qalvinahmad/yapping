import assert from "node:assert/strict";
import { test } from "node:test";

import { matchVoiceCommand } from "../commands.js";

// Shared fixtures from spec/commands-contract.md — must match Dart and Swift suites.

test("tambah tugas beli kopi -> add_task", () => {
  assert.deepEqual(matchVoiceCommand("tambah tugas beli kopi"), {
    type: "add_task",
    title: "beli kopi",
  });
});

test("add task buy coffee -> add_task", () => {
  assert.deepEqual(matchVoiceCommand("add task buy coffee"), {
    type: "add_task",
    title: "buy coffee",
  });
});

test("Tambah Tugas: beli kopi -> add_task (colon + case-insensitive)", () => {
  assert.deepEqual(matchVoiceCommand("Tambah Tugas: beli kopi"), {
    type: "add_task",
    title: "beli kopi",
  });
});

test("cari catatan flutter -> search", () => {
  assert.deepEqual(matchVoiceCommand("cari catatan flutter"), {
    type: "search",
    query: "flutter",
  });
});

test("search for flutter notes -> search", () => {
  assert.deepEqual(matchVoiceCommand("search for flutter notes"), {
    type: "search",
    query: "flutter notes",
  });
});

test("ringkas dokumen ini -> summarize", () => {
  assert.deepEqual(matchVoiceCommand("ringkas dokumen ini"), { type: "summarize" });
});

test("summarize this -> summarize", () => {
  assert.deepEqual(matchVoiceCommand("summarize this"), { type: "summarize" });
});

test("besok beli kopi -> null (normal dictation)", () => {
  assert.equal(matchVoiceCommand("besok beli kopi"), null);
});

test("tambah tugas (no title) -> null", () => {
  assert.equal(matchVoiceCommand("tambah tugas"), null);
});

test("empty/whitespace -> null", () => {
  assert.equal(matchVoiceCommand(""), null);
  assert.equal(matchVoiceCommand("   "), null);
});

test("punctuation added by speech engines is ignored", () => {
  assert.deepEqual(matchVoiceCommand("Search for pet tracker."), { type: "search", query: "pet tracker" });
  assert.deepEqual(matchVoiceCommand("Add task, buy coffee."), { type: "add_task", title: "buy coffee" });
  assert.deepEqual(matchVoiceCommand("Add a task. Buy coffee."), { type: "add_task", title: "Buy coffee" });
  assert.deepEqual(matchVoiceCommand("Ringkas."), { type: "summarize" });
  assert.equal(matchVoiceCommand("Tambah tugas."), null);
});
