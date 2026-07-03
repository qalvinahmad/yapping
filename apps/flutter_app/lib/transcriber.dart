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

/// Transcribe a recorded WAV file, then run the shared post-processing
/// pipeline (fillers → dictionary → optional LLM cleanup).
///
/// On-device transcription can take a while on first run (model download),
/// so a longer timeout applies to the local provider.
Future<TranscriptionResult> transcribeFile(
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

  final llm = settings.llmCleanup && settings.openrouterApiKey.isNotEmpty
      ? OpenRouterClient(
          OpenRouterConfig(apiKey: settings.openrouterApiKey, appTitle: 'Yapping'),
        )
      : null;
  final cleaned = await postProcess(result.text, llm: llm);

  return TranscriptionResult(
    text: cleaned,
    providerId: result.providerId,
    model: result.model,
    elapsedMs: result.elapsedMs,
  );
}
