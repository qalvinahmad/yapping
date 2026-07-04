export {
  TranscriptionError,
  type AudioSource,
  type DictionaryRule,
  type HistoryEntry,
  type ModelOption,
  type SttProvider,
  type TranscriptionErrorCode,
  type TranscriptionRequest,
  type TranscriptionResult,
} from "./types.js";

export {
  appendAudioFile,
  audioToBase64,
  audioToBlob,
  base64ToBytes,
  blobToBase64,
  bytesToBase64,
  openRouterAudioFormat,
} from "./audio.js";

export {
  OPENAI_COMPATIBLE_PRESETS,
  OpenAICompatibleStt,
  type OpenAICompatibleConfig,
} from "./providers/openaiCompatible.js";

export { DEEPGRAM_MODELS, DeepgramStt, type DeepgramConfig } from "./providers/deepgram.js";

export {
  ELEVENLABS_MODELS,
  ElevenLabsStt,
  type ElevenLabsConfig,
} from "./providers/elevenlabs.js";

export { OpenRouterClient, type OpenRouterConfig } from "./providers/openrouter.js";

export { DEFAULT_TIMEOUT_MS, transcribeWithFallback, type FallbackOptions } from "./fallback.js";

export {
  DEFAULT_FILLER_WORDS,
  applyDictionary,
  postProcess,
  removeFillerWords,
  type CleanupLlm,
  type PostProcessOptions,
} from "./postprocess.js";

export {
  CAPTURED_KINDS,
  extractIntents,
  parseCaptureJson,
  type CapturedItem,
  type CapturedKind,
  type IntentLlm,
} from "./capture.js";

export { matchVoiceCommand, type VoiceCommand } from "./commands.js";

export {
  EMBEDDINGS_PRESETS,
  EmbeddingsClient,
  embeddingText,
  type EmbeddingsConfig,
} from "./embeddings.js";

export {
  cosineSimilarity,
  findRelated,
  type RelatedItem,
  type VectorCandidate,
} from "./memory.js";

export { resolveSpokenDate, type ResolvedDate } from "./dates.js";

export {
  buildGoogleCalendarUrl,
  buildIcsEvent,
  buildMailtoUrl,
  planAction,
  type PlannedAction,
} from "./actions.js";

export {
  CAPTURE_SYSTEM_PROMPT,
  CLEANUP_SYSTEM_PROMPT,
  SUMMARY_SYSTEM_PROMPT,
  TRANSLATE_SYSTEM_PROMPT,
} from "./prompts.js";
