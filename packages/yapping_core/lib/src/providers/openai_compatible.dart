import 'package:http/http.dart' as http;

import '../internal.dart';
import '../types.dart';

class OpenAICompatibleConfig {
  /// e.g. https://api.groq.com/openai/v1 or http://127.0.0.1:8080/v1
  final String baseUrl;

  /// Optional for localhost servers.
  final String? apiKey;
  final String defaultModel;
  final String displayName;

  /// Localhost servers don't need a key; cloud presets do.
  final bool requiresApiKey;

  const OpenAICompatibleConfig({
    required this.baseUrl,
    this.apiKey,
    required this.defaultModel,
    this.displayName = 'OpenAI-compatible',
    this.requiresApiKey = true,
  });

  static OpenAICompatibleConfig groq({String? apiKey}) => OpenAICompatibleConfig(
        baseUrl: 'https://api.groq.com/openai/v1',
        apiKey: apiKey,
        defaultModel: 'whisper-large-v3',
        displayName: 'Groq (Whisper)',
      );

  static OpenAICompatibleConfig openAI({String? apiKey}) => OpenAICompatibleConfig(
        baseUrl: 'https://api.openai.com/v1',
        apiKey: apiKey,
        defaultModel: 'gpt-4o-mini-transcribe',
        displayName: 'OpenAI',
      );

  static OpenAICompatibleConfig localServer({
    String baseUrl = 'http://127.0.0.1:8080/v1',
  }) =>
      OpenAICompatibleConfig(
        baseUrl: baseUrl,
        defaultModel: 'whisper-1',
        displayName: 'Local server (whisper.cpp / faster-whisper)',
        requiresApiKey: false,
      );
}

/// POST {baseUrl}/audio/transcriptions — covers OpenAI, Groq, and any local
/// OpenAI-compatible whisper server with a single client.
class OpenAICompatibleStt implements SttProvider {
  final OpenAICompatibleConfig config;

  const OpenAICompatibleStt(this.config);

  @override
  String get id => 'openai-compatible';

  @override
  String get displayName => config.displayName;

  @override
  bool get isConfigured => config.requiresApiKey
      ? (config.apiKey?.isNotEmpty ?? false)
      : config.baseUrl.isNotEmpty;

  @override
  Future<TranscriptionResult> transcribe(TranscriptionRequest request) async {
    if (!isConfigured) {
      throw TranscriptionException(
        TranscriptionErrorCode.missingApiKey,
        '$displayName API key not set',
        providerId: id,
      );
    }

    final model = request.model ?? config.defaultModel;
    final baseUrl = config.baseUrl.endsWith('/')
        ? config.baseUrl.substring(0, config.baseUrl.length - 1)
        : config.baseUrl;

    final multipart = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/audio/transcriptions'),
    );
    if (config.apiKey != null && config.apiKey!.isNotEmpty) {
      multipart.headers['Authorization'] = 'Bearer ${config.apiKey}';
    }
    multipart.files.add(http.MultipartFile.fromBytes(
      'file',
      await audioBytes(request.audio),
      filename: request.audio.fileName,
    ));
    multipart.fields['model'] = model;
    if (request.language != 'auto') {
      multipart.fields['language'] = request.language;
    }
    if (request.prompt != null) {
      multipart.fields['prompt'] = request.prompt!;
    }
    multipart.fields['response_format'] = 'json';

    final stopwatch = Stopwatch()..start();
    final json = await sendForJson(multipart, id);

    return TranscriptionResult(
      text: requireText(json['text'], id),
      providerId: id,
      model: model,
      elapsedMs: stopwatch.elapsedMilliseconds,
    );
  }
}
