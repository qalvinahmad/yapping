import { TranscriptionError } from "./types.js";

/**
 * fetch wrapper that maps failures onto the spec's error taxonomy so the
 * fallback policy can reason about them.
 */
export async function requestJson(
  url: string,
  init: RequestInit,
  providerId: string,
): Promise<unknown> {
  let response: Response;
  try {
    response = await fetch(url, init);
  } catch (error) {
    if (error instanceof DOMException && error.name === "AbortError") {
      throw new TranscriptionError("timeout", `${providerId} request aborted`, {
        providerId,
        cause: error,
      });
    }
    throw new TranscriptionError("network", `${providerId} network error`, {
      providerId,
      cause: error,
    });
  }

  if (!response.ok) {
    let detail = "";
    try {
      detail = (await response.text()).slice(0, 500);
    } catch {
      // body unavailable; status alone is enough for the fallback policy
    }
    throw new TranscriptionError(
      "api",
      `${providerId} API error ${response.status}: ${detail}`,
      { statusCode: response.status, providerId },
    );
  }

  try {
    return await response.json();
  } catch (error) {
    throw new TranscriptionError(
      "invalid_response",
      `${providerId} returned unparseable JSON`,
      { providerId, cause: error },
    );
  }
}

export function requireText(
  value: unknown,
  providerId: string,
): string {
  if (typeof value !== "string") {
    throw new TranscriptionError(
      "invalid_response",
      `${providerId} response missing transcript text`,
      { providerId },
    );
  }
  const text = value.trim();
  if (text.length === 0) {
    throw new TranscriptionError(
      "empty_transcription",
      `${providerId} returned empty text`,
      { providerId },
    );
  }
  return text;
}
