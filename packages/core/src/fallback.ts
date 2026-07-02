import {
  TranscriptionError,
  type SttProvider,
  type TranscriptionRequest,
  type TranscriptionResult,
} from "./types.js";

/** Per-attempt timeout default, from the spec (OpenWispher's value). */
export const DEFAULT_TIMEOUT_MS = 8000;

export interface FallbackOptions {
  primary: SttProvider;
  fallback?: SttProvider;
  timeoutMs?: number;
}

async function attemptWithTimeout(
  provider: SttProvider,
  request: TranscriptionRequest,
  timeoutMs: number,
): Promise<TranscriptionResult> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    return await provider.transcribe(request, { signal: controller.signal });
  } catch (error) {
    if (controller.signal.aborted) {
      throw new TranscriptionError("timeout", `${provider.displayName} did not respond in time`, {
        providerId: provider.id,
        cause: error,
      });
    }
    throw error;
  } finally {
    clearTimeout(timer);
  }
}

/**
 * Try the primary provider; on a retryable failure (timeout / 429 / 5xx /
 * network), retry once through the configured fallback provider.
 */
export async function transcribeWithFallback(
  request: TranscriptionRequest,
  options: FallbackOptions,
): Promise<TranscriptionResult> {
  const timeoutMs = options.timeoutMs ?? DEFAULT_TIMEOUT_MS;
  try {
    return await attemptWithTimeout(options.primary, request, timeoutMs);
  } catch (error) {
    const canFallback =
      error instanceof TranscriptionError &&
      error.shouldTryFallback &&
      options.fallback !== undefined &&
      options.fallback.isConfigured();
    if (!canFallback) throw error;
    return attemptWithTimeout(options.fallback as SttProvider, request, timeoutMs);
  }
}
