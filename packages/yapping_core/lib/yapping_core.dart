/// Shared dictation core: STT providers, fallback orchestration,
/// post-processing. Dart mirror of `@yapping/core` — behavior is defined by
/// `spec/provider-contract.md` at the repo root.
library;

export 'src/types.dart';
export 'src/actions.dart';
export 'src/capture.dart';
export 'src/commands.dart';
export 'src/dates.dart';
export 'src/embeddings.dart';
export 'src/fallback.dart';
export 'src/memory.dart';
export 'src/postprocess.dart';
export 'src/prompts.dart';
export 'src/providers/openai_compatible.dart';
export 'src/providers/deepgram.dart';
export 'src/providers/elevenlabs.dart';
export 'src/providers/openrouter.dart';
