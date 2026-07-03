import 'dart:convert';

import 'package:http/http.dart' as http;

import '../capture.dart';
import '../internal.dart';
import '../postprocess.dart';
import '../prompts.dart';
import '../types.dart';

const _openRouterBaseUrl = 'https://openrouter.ai/api/v1';

const _transcribeInstruction =
    'Transcribe this audio verbatim in its original language. '
    'Return ONLY the transcription text with sensible punctuation — '
    'no preamble, no quotes, no commentary.';

class OpenRouterConfig {
  final String? apiKey;

  /// Audio-capable chat model for STT.
  final String defaultSttModel;

  /// Text model for cleanup/summaries.
  final String defaultLlmModel;

  /// Optional attribution headers (OpenRouter ranks apps by these).
  final String? appUrl;
  final String? appTitle;

  /// Point at another OpenAI-compatible chat endpoint (e.g. Ollama) for LLM calls.
  final String baseUrl;

  const OpenRouterConfig({
    this.apiKey,
    this.defaultSttModel = 'google/gemini-2.5-flash',
    this.defaultLlmModel = 'google/gemini-2.5-flash',
    this.appUrl,
    this.appTitle,
    this.baseUrl = _openRouterBaseUrl,
  });
}

/// OpenRouter has no /audio/transcriptions endpoint. STT goes through
/// audio-capable chat models via `input_audio` content parts (wav/mp3 base64).
/// The same client doubles as the LLM backend for cleanup and summaries.
class OpenRouterClient implements SttProvider, CleanupLlm, IntentLlm {
  final OpenRouterConfig config;

  const OpenRouterClient(this.config);

  @override
  String get id => 'openrouter';

  @override
  String get displayName => 'OpenRouter';

  @override
  bool get isConfigured => config.apiKey?.isNotEmpty ?? false;

  Map<String, String> _headers() => {
        'Content-Type': 'application/json',
        if (config.apiKey != null && config.apiKey!.isNotEmpty)
          'Authorization': 'Bearer ${config.apiKey}',
        if (config.appUrl != null) 'HTTP-Referer': config.appUrl!,
        if (config.appTitle != null) 'X-Title': config.appTitle!,
      };

  Future<String> _chat(Map<String, dynamic> body) async {
    final baseUrl = config.baseUrl.endsWith('/')
        ? config.baseUrl.substring(0, config.baseUrl.length - 1)
        : config.baseUrl;
    final request = http.Request('POST', Uri.parse('$baseUrl/chat/completions'))
      ..headers.addAll(_headers())
      ..body = jsonEncode(body);

    final json = await sendForJson(request, id);
    final choices = json['choices'] as List<dynamic>?;
    final message =
        (choices?.firstOrNull as Map<String, dynamic>?)?['message']
            as Map<String, dynamic>?;
    return requireText(message?['content'], id);
  }

  @override
  Future<TranscriptionResult> transcribe(TranscriptionRequest request) async {
    if (!isConfigured) {
      throw TranscriptionException(
        TranscriptionErrorCode.missingApiKey,
        'OpenRouter API key not set',
        providerId: id,
      );
    }

    final model = request.model ?? config.defaultSttModel;
    final base64Audio = base64Encode(await audioBytes(request.audio));
    final languageHint = request.language != 'auto'
        ? ' The audio language is "${request.language}".'
        : '';

    final stopwatch = Stopwatch()..start();
    final text = await _chat({
      'model': model,
      'temperature': 0,
      'messages': [
        {
          'role': 'user',
          'content': [
            {'type': 'text', 'text': '$_transcribeInstruction$languageHint'},
            {
              'type': 'input_audio',
              'input_audio': {
                'data': base64Audio,
                'format': openRouterAudioFormat(request.audio.mimeType),
              },
            },
          ],
        },
      ],
    });

    return TranscriptionResult(
      text: text,
      providerId: id,
      model: model,
      elapsedMs: stopwatch.elapsedMilliseconds,
    );
  }

  /// Generic system+user chat call (capture engine, custom prompts). Unlike
  /// [transcribe], this works keyless so local Ollama endpoints just work.
  @override
  Future<String> complete(
    String system,
    String user, {
    String? model,
    double temperature = 0,
  }) =>
      _chat({
        'model': model ?? config.defaultLlmModel,
        'temperature': temperature,
        'messages': [
          {'role': 'system', 'content': system},
          {'role': 'user', 'content': user},
        ],
      });

  /// Grammar/punctuation polish. Uses spec/prompts/cleanup.md.
  @override
  Future<String> cleanup(String text, {String? model}) =>
      complete(cleanupSystemPrompt, text, model: model, temperature: 0.2);

  /// Translate to a target language. Uses spec/prompts/translate.md.
  Future<String> translate(String text, String targetLanguage, {String? model}) =>
      complete(
        translateSystemPrompt.replaceFirst('{{TARGET}}', targetLanguage),
        text,
        model: model,
        temperature: 0.2,
      );

  /// Structured notes from a long transcript. Uses spec/prompts/summary.md.
  Future<String> summarize(String transcript, {String? model}) =>
      complete(summarySystemPrompt, transcript, model: model, temperature: 0.3);
}
