import assert from "node:assert/strict";
import { test } from "node:test";

import {
  audioToBase64,
  base64ToBytes,
  bytesToBase64,
  openRouterAudioFormat,
} from "../audio.js";

test("base64 round-trip", () => {
  const bytes = new Uint8Array([0, 1, 2, 250, 255]);
  assert.deepEqual(base64ToBytes(bytesToBase64(bytes)), bytes);
});

test("audioToBase64 passes base64 sources through", async () => {
  const base64 = bytesToBase64(new Uint8Array([1, 2, 3]));
  const result = await audioToBase64({
    kind: "base64",
    base64,
    fileName: "a.wav",
    mimeType: "audio/wav",
  });
  assert.equal(result, base64);
});

test("audioToBase64 converts blobs", async () => {
  const bytes = new Uint8Array([9, 8, 7]);
  const blob = new Blob([bytes]);
  const result = await audioToBase64({
    kind: "blob",
    blob,
    fileName: "a.wav",
    mimeType: "audio/wav",
  });
  assert.deepEqual(base64ToBytes(result), bytes);
});

test("openRouterAudioFormat maps mime types", () => {
  assert.equal(openRouterAudioFormat("audio/wav"), "wav");
  assert.equal(openRouterAudioFormat("audio/mpeg"), "mp3");
  assert.equal(openRouterAudioFormat("audio/mp3"), "mp3");
  // Anything else defaults to wav; apps should record wav/mp3 for OpenRouter.
  assert.equal(openRouterAudioFormat("audio/mp4"), "wav");
});
