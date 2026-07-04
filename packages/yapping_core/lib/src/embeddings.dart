import 'dart:convert';

import 'package:http/http.dart' as http;

import 'capture.dart';
import 'internal.dart';
import 'types.dart';

/// OpenAI-compatible /embeddings client. Works keyless against local Ollama
/// (nomic-embed-text, bge-m3) and with a key against OpenAI.
/// Spec: spec/memory-action-contract.md.
class EmbeddingsConfig {
  final String baseUrl;
  final String? apiKey;
  final String model;

  const EmbeddingsConfig({
    required this.baseUrl,
    this.apiKey,
    required this.model,
  });

  static EmbeddingsConfig ollama({
    String baseUrl = 'http://localhost:11434/v1',
    String model = 'nomic-embed-text',
  }) =>
      EmbeddingsConfig(baseUrl: baseUrl, model: model);

  static EmbeddingsConfig openAI({required String apiKey}) => EmbeddingsConfig(
        baseUrl: 'https://api.openai.com/v1',
        apiKey: apiKey,
        model: 'text-embedding-3-small',
      );
}

/// Text embedded for an item: title + details.
String embeddingText(CapturedItem item) =>
    '${item.title}. ${item.details ?? ''}'.trim();

class EmbeddingsClient {
  final EmbeddingsConfig config;

  const EmbeddingsClient(this.config);

  Future<List<List<double>>> embed(List<String> texts) async {
    if (texts.isEmpty) return [];
    final baseUrl = config.baseUrl.endsWith('/')
        ? config.baseUrl.substring(0, config.baseUrl.length - 1)
        : config.baseUrl;
    final request = http.Request('POST', Uri.parse('$baseUrl/embeddings'))
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode({'model': config.model, 'input': texts});
    if (config.apiKey != null && config.apiKey!.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer ${config.apiKey}';
    }

    final json = await sendForJson(request, 'embeddings');
    final data = json['data'];
    if (data is! List || data.length != texts.length) {
      throw const TranscriptionException(
        TranscriptionErrorCode.invalidResponse,
        'Embeddings response missing data array',
      );
    }
    return data.map((entry) {
      final embedding = (entry as Map<String, dynamic>)['embedding'];
      if (embedding is! List) {
        throw const TranscriptionException(
          TranscriptionErrorCode.invalidResponse,
          'Embedding entry missing vector',
        );
      }
      return embedding.map((v) => (v as num).toDouble()).toList();
    }).toList();
  }
}
