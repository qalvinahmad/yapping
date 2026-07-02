import assert from "node:assert/strict";
import { test } from "node:test";

import { transcribeWithFallback } from "../fallback.js";
import {
  TranscriptionError,
  type SttProvider,
  type TranscriptionRequest,
  type TranscriptionResult,
} from "../types.js";

const request: TranscriptionRequest = {
  audio: { kind: "base64", base64: "AAAA", fileName: "a.wav", mimeType: "audio/wav" },
};

function fakeProvider(
  id: string,
  behavior: (signal?: AbortSignal) => Promise<TranscriptionResult>,
  configured = true,
): SttProvider {
  return {
    id,
    displayName: id,
    isConfigured: () => configured,
    transcribe: (_req, opts) => behavior(opts?.signal),
  };
}

function ok(id: string): TranscriptionResult {
  return { text: `from ${id}`, providerId: id, model: "m", elapsedMs: 1 };
}

// Shared fixture: api/429 → fallback used.
test("falls back on HTTP 429", async () => {
  const primary = fakeProvider("primary", async () => {
    throw new TranscriptionError("api", "rate limited", { statusCode: 429 });
  });
  const fallback = fakeProvider("fallback", async () => ok("fallback"));
  const result = await transcribeWithFallback(request, { primary, fallback });
  assert.equal(result.providerId, "fallback");
});

test("falls back on HTTP 500 and network errors", async () => {
  for (const error of [
    new TranscriptionError("api", "server", { statusCode: 500 }),
    new TranscriptionError("network", "offline"),
  ]) {
    const primary = fakeProvider("primary", async () => {
      throw error;
    });
    const fallback = fakeProvider("fallback", async () => ok("fallback"));
    const result = await transcribeWithFallback(request, { primary, fallback });
    assert.equal(result.providerId, "fallback");
  }
});

// Shared fixture: api/401 → no fallback, error surfaces.
test("does not fall back on HTTP 401", async () => {
  const primary = fakeProvider("primary", async () => {
    throw new TranscriptionError("api", "bad key", { statusCode: 401 });
  });
  const fallback = fakeProvider("fallback", async () => ok("fallback"));
  await assert.rejects(
    () => transcribeWithFallback(request, { primary, fallback }),
    (error: TranscriptionError) => error.statusCode === 401,
  );
});

test("does not fall back on empty transcription or missing key", async () => {
  for (const code of ["empty_transcription", "missing_api_key"] as const) {
    const primary = fakeProvider("primary", async () => {
      throw new TranscriptionError(code, code);
    });
    const fallback = fakeProvider("fallback", async () => ok("fallback"));
    await assert.rejects(
      () => transcribeWithFallback(request, { primary, fallback }),
      (error: TranscriptionError) => error.code === code,
    );
  }
});

// Shared fixture: primary slower than timeoutMs → fallback result returned.
test("primary timeout triggers fallback", async () => {
  const primary = fakeProvider("primary", (signal) => {
    return new Promise((_resolve, reject) => {
      signal?.addEventListener("abort", () =>
        reject(new DOMException("aborted", "AbortError")),
      );
    });
  });
  const fallback = fakeProvider("fallback", async () => ok("fallback"));
  const result = await transcribeWithFallback(request, {
    primary,
    fallback,
    timeoutMs: 50,
  });
  assert.equal(result.providerId, "fallback");
});

test("unconfigured fallback is not used", async () => {
  const primary = fakeProvider("primary", async () => {
    throw new TranscriptionError("network", "offline");
  });
  const fallback = fakeProvider("fallback", async () => ok("fallback"), false);
  await assert.rejects(
    () => transcribeWithFallback(request, { primary, fallback }),
    (error: TranscriptionError) => error.code === "network",
  );
});

test("fallback errors propagate", async () => {
  const primary = fakeProvider("primary", async () => {
    throw new TranscriptionError("timeout", "slow");
  });
  const fallback = fakeProvider("fallback", async () => {
    throw new TranscriptionError("api", "also down", { statusCode: 503 });
  });
  await assert.rejects(
    () => transcribeWithFallback(request, { primary, fallback }),
    (error: TranscriptionError) => error.statusCode === 503,
  );
});
