import 'package:yapping_core/yapping_core.dart';

import 'settings_store.dart';

SttProvider buildProvider(AppSettings settings) {
  switch (settings.provider) {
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
    case ProviderChoice.localServer:
      return false;
  }
}

/// Transcribe a recorded WAV file, then run the shared post-processing
/// pipeline (fillers → dictionary → optional LLM cleanup).
Future<TranscriptionResult> transcribeFile(
  String path,
  AppSettings settings,
) async {
  final provider = buildProvider(settings);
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
