import 'package:yapping_core/yapping_core.dart';

import 'local_whisper.dart';
import 'settings_store.dart';

SttProvider buildProvider(
  AppSettings settings, {
  void Function(String status)? onStatus,
}) {
  switch (settings.provider) {
    case ProviderChoice.local:
      return LocalWhisperStt(settings.localModel, onStatus: onStatus);
    case ProviderChoice.groq:
      return OpenAICompatibleStt(
        OpenAICompatibleConfig.groq(apiKey: settings.groqApiKey),
      );
    case ProviderChoice.openai:
      return OpenAICompatibleStt(
        OpenAICompatibleConfig.openAI(apiKey: settings.openaiApiKey),
      );
    case ProviderChoice.localServer:
      return OpenAICompatibleStt(
        OpenAICompatibleConfig.localServer(baseUrl: settings.localServerUrl),
      );
    case ProviderChoice.deepgram:
      return DeepgramStt(apiKey: settings.deepgramApiKey);
    case ProviderChoice.elevenlabs:
      return ElevenLabsStt(apiKey: settings.elevenlabsApiKey);
    case ProviderChoice.openrouter:
      return OpenRouterClient(
        OpenRouterConfig(apiKey: settings.openrouterApiKey, appTitle: 'Yapping'),
      );
  }
}

bool providerNeedsKey(AppSettings settings) {
  switch (settings.provider) {
    case ProviderChoice.groq:
      return settings.groqApiKey.isEmpty;
    case ProviderChoice.openai:
      return settings.openaiApiKey.isEmpty;
    case ProviderChoice.deepgram:
      return settings.deepgramApiKey.isEmpty;
    case ProviderChoice.elevenlabs:
      return settings.elevenlabsApiKey.isEmpty;
    case ProviderChoice.openrouter:
      return settings.openrouterApiKey.isEmpty;
    case ProviderChoice.local:
    case ProviderChoice.localServer:
      return false;
  }
}

/// LLM client for cleanup/capture. `llmBaseUrl` points at any OpenAI-compatible
/// chat endpoint (e.g. local Ollama http://localhost:11434/v1, keyless);
/// empty means OpenRouter with the user's key.
OpenRouterClient? makeLlm(AppSettings settings) {
  if (settings.llmBaseUrl.isNotEmpty) {
    return OpenRouterClient(OpenRouterConfig(
      apiKey: settings.openrouterApiKey.isEmpty ? null : settings.openrouterApiKey,
      baseUrl: settings.llmBaseUrl,
      appTitle: 'Yapping',
      defaultLlmModel: 'qwen3:8b',
    ));
  }
  if (settings.openrouterApiKey.isNotEmpty) {
    return OpenRouterClient(OpenRouterConfig(
      apiKey: settings.openrouterApiKey,
      appTitle: 'Yapping',
    ));
  }
  return null;
}

class TranscribeOutcome {
  final String text;
  final String providerId;
  final String model;

  /// Structured intents from the Capture Engine (empty when capture is off).
  final List<CapturedItem> captured;

  /// Instant Translation output (null when translation is off or fails).
  final String? translatedText;

  /// Set when the raw transcript matched an explicit Voice Command. When
  /// present, [text] is the raw utterance and cleanup/capture/translation
  /// were skipped — the caller executes the command instead.
  final VoiceCommand? command;

  const TranscribeOutcome({
    required this.text,
    required this.providerId,
    required this.model,
    required this.captured,
    this.translatedText,
    this.command,
  });
}

/// Transcribe a recorded WAV file, run the shared post-processing pipeline
/// (fillers → dictionary → optional LLM cleanup), then the Capture Engine.
///
/// On-device transcription can take a while on first run (model download),
/// so a longer timeout applies to the local provider.
Future<TranscribeOutcome> transcribeFile(
  String path,
  AppSettings settings, {
  void Function(String status)? onStatus,
}) async {
  final provider = buildProvider(settings, onStatus: onStatus);
  final result = await transcribeWithFallback(
    TranscriptionRequest(
      audio: AudioSource.file(
        path,
        fileName: 'dictation.wav',
        mimeType: 'audio/wav',
      ),
      language: settings.language,
    ),
    primary: provider,
    timeout: settings.provider == ProviderChoice.local
        ? const Duration(minutes: 10)
        : defaultTimeout,
  );

  // Voice Commands: checked on the raw transcript, before any processing —
  // see spec/commands-contract.md for why. A match skips cleanup/capture/
  // translation entirely; the caller executes the command instead.
  if (settings.commandsEnabled) {
    final command = matchVoiceCommand(result.text);
    if (command != null) {
      return TranscribeOutcome(
        text: result.text,
        providerId: result.providerId,
        model: result.model,
        captured: const [],
        command: command,
      );
    }
  }

  final llm = makeLlm(settings);
  final cleaned = await postProcess(
    result.text,
    llm: settings.llmCleanup ? llm : null,
  );

  // Capture Engine: transcript → structured intents for the AI Inbox.
  // Runs on the original-language text — translation (below) never affects
  // what gets captured, so Inbox items keep the speaker's language.
  var captured = const <CapturedItem>[];
  if (settings.captureEnabled && llm != null) {
    onStatus?.call('Extracting tasks & ideas…');
    try {
      captured = await extractIntents(cleaned, llm);
    } catch (_) {
      // Capture is best-effort; the dictation result must never be lost to it.
    }
  }

  // Instant Translation: best-effort — a failed call just omits translatedText.
  String? translatedText;
  if (settings.translateEnabled && llm != null) {
    onStatus?.call('Translating to ${settings.translateTargetLanguage.label}…');
    try {
      translatedText =
          await llm.translate(cleaned, settings.translateTargetLanguage.label);
    } catch (_) {
      // Fall back to showing only the original text.
    }
  }

  return TranscribeOutcome(
    text: cleaned,
    providerId: result.providerId,
    model: result.model,
    captured: captured,
    translatedText: translatedText,
  );
}
