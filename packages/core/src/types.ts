/**
 * Core types. Mirrors spec/provider-contract.md — change the spec first.
 */

/** Audio in one of three transports so the same core works on web, RN, and Node. */
export type AudioSource =
  | { kind: "blob"; blob: Blob; fileName: string; mimeType: string }
  | { kind: "base64"; base64: string; fileName: string; mimeType: string }
  /** React Native: local file URI, sent via RN's FormData file object. */
  | { kind: "fileUri"; uri: string; fileName: string; mimeType: string };

export interface TranscriptionRequest {
  audio: AudioSource;
  /** Provider-specific model id; provider default used when omitted. */
  model?: string;
  /** "auto" (default) omits the language parameter; otherwise an ISO/BCP-47 code. */
  language?: string;
  /** Optional biasing prompt, passed through when the provider supports it. */
  prompt?: string;
}

export interface TranscriptionResult {
  text: string;
  providerId: string;
  model: string;
  elapsedMs: number;
}

export interface SttProvider {
  readonly id: string;
  readonly displayName: string;
  isConfigured(): boolean;
  transcribe(
    request: TranscriptionRequest,
    options?: { signal?: AbortSignal },
  ): Promise<TranscriptionResult>;
}

export type TranscriptionErrorCode =
  | "timeout"
  | "network"
  | "api"
  | "missing_api_key"
  | "empty_transcription"
  | "invalid_response";

export class TranscriptionError extends Error {
  readonly code: TranscriptionErrorCode;
  readonly statusCode?: number;
  readonly providerId?: string;

  constructor(
    code: TranscriptionErrorCode,
    message: string,
    options?: { statusCode?: number; providerId?: string; cause?: unknown },
  ) {
    super(message, { cause: options?.cause });
    this.name = "TranscriptionError";
    this.code = code;
    this.statusCode = options?.statusCode;
    this.providerId = options?.providerId;
  }

  /** Fallback policy from spec: retry only when a second provider could plausibly succeed. */
  get shouldTryFallback(): boolean {
    switch (this.code) {
      case "timeout":
      case "network":
        return true;
      case "api":
        return this.statusCode === 429 || (this.statusCode ?? 0) >= 500;
      default:
        return false;
    }
  }
}

export interface ModelOption {
  id: string;
  name: string;
  description: string;
}

export interface DictionaryRule {
  from: string;
  to: string;
}

/** A single dictation history entry; storage is app-side. */
export interface HistoryEntry {
  id: string;
  text: string;
  providerId: string;
  model: string;
  createdAt: string; // ISO 8601
  favorite: boolean;
}
