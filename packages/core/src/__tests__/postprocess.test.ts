import assert from "node:assert/strict";
import { test } from "node:test";

import { applyDictionary, postProcess, removeFillerWords } from "../postprocess.js";

// Shared fixture from spec/provider-contract.md — must also pass in the Dart suite.
test("removeFillerWords strips standalone fillers and tidies punctuation", () => {
  assert.equal(
    removeFillerWords("um, I think, uh, this works, hmm"),
    "I think, this works",
  );
});

test("removeFillerWords keeps filler substrings inside real words", () => {
  assert.equal(removeFillerWords("the summer drummer hummed"), "the summer drummer hummed");
});

test("removeFillerWords supports extra fillers", () => {
  assert.equal(removeFillerWords("anu saya mau makan", ["anu"]), "saya mau makan");
});

test("removeFillerWords collapses doubled spaces", () => {
  assert.equal(removeFillerWords("hello um world"), "hello world");
});

// Shared fixture from spec/provider-contract.md.
test("applyDictionary replaces whole words case-insensitively", () => {
  assert.equal(applyDictionary("send to jon", [{ from: "jon", to: "John" }]), "send to John");
});

test("applyDictionary does not replace substrings", () => {
  assert.equal(applyDictionary("jonathan and jon", [{ from: "jon", to: "John" }]), "jonathan and John");
});

test("applyDictionary handles regex metacharacters in rules", () => {
  assert.equal(applyDictionary("use c++ here", [{ from: "c++", to: "C++" }]), "use C++ here");
});

test("postProcess runs fillers then dictionary then llm in order", async () => {
  const calls: string[] = [];
  const fakeLlm = {
    async cleanup(text: string): Promise<string> {
      calls.push(text);
      return `${text}.`;
    },
  };
  const result = await postProcess("um send to jon", {
    dictionary: [{ from: "jon", to: "John" }],
    llm: fakeLlm,
  });
  assert.equal(result, "send to John.");
  assert.deepEqual(calls, ["send to John"]);
});

test("postProcess without llm is fully offline", async () => {
  assert.equal(await postProcess("uh hello"), "hello");
});

test("strips Indonesian fillers", () => {
  assert.equal(removeFillerWords("ehm, saya eee mau pulang"), "saya mau pulang");
});

test("a failed or empty cleanup keeps the dictation", async () => {
  const failing = { cleanup: async (): Promise<string> => Promise.reject(new Error("500")) };
  const empty = { cleanup: async (): Promise<string> => " " };
  assert.equal(await postProcess("um hello", { llm: failing }), "hello");
  assert.equal(await postProcess("um hello", { llm: empty }), "hello");
});
