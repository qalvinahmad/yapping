import 'dart:typed_data';

/// Audio input for transcription. Exactly one of [bytes] or [filePath] is set.
class AudioSource {
  final Uint8List? bytes;
  final String? filePath;
  final String fileName;
  final String mimeType;

  const AudioSource.bytes(
    Uint8List this.bytes, {
    required this.fileName,
    required this.mimeType,
  }) : filePath = null;

  const AudioSource.file(
    String this.filePath, {
    required this.fileName,
    required this.mimeType,
  }) : bytes = null;
}

class TranscriptionRequest {
  final AudioSource audio;

  /// Provider-specific model id; provider default used when null.
  final String? model;

  /// "auto" (default) omits the language parameter; otherwise an ISO/BCP-47 code.
  final String language;
  final String? prompt;

  const TranscriptionRequest({
    required this.audio,
    this.model,
    this.language = 'auto',
    this.prompt,
  });
}

class TranscriptionResult {
  final String text;
  final String providerId;
  final String model;
  final int elapsedMs;

  const TranscriptionResult({
    required this.text,
    required this.providerId,
    required this.model,
    required this.elapsedMs,
  });
}

abstract interface class SttProvider {
  String get id;
  String get displayName;
  bool get isConfigured;
  Future<TranscriptionResult> transcribe(TranscriptionRequest request);
}

enum TranscriptionErrorCode {
  timeout,
  network,
  api,
  missingApiKey,
  emptyTranscription,
  invalidResponse,
}

class TranscriptionException implements Exception {
  final TranscriptionErrorCode code;
  final String message;
  final int? statusCode;
  final String? providerId;

  const TranscriptionException(
    this.code,
    this.message, {
    this.statusCode,
    this.providerId,
  });

  /// Fallback policy from the spec: retry only when a second provider could
  /// plausibly succeed.
  bool get shouldTryFallback => switch (code) {
        TranscriptionErrorCode.timeout || TranscriptionErrorCode.network => true,
        TranscriptionErrorCode.api =>
          statusCode == 429 || (statusCode ?? 0) >= 500,
        _ => false,
      };

  @override
  String toString() => 'TranscriptionException($code): $message';
}

class ModelOption {
  final String id;
  final String name;
  final String description;

  const ModelOption({
    required this.id,
    required this.name,
    required this.description,
  });
}

class DictionaryRule {
  final String from;
  final String to;

  const DictionaryRule({required this.from, required this.to});
}

/// A single dictation history entry; persistence is app-side.
class HistoryEntry {
  final String id;
  final String text;
  final String providerId;
  final String model;
  final DateTime createdAt;
  final bool favorite;

  const HistoryEntry({
    required this.id,
    required this.text,
    required this.providerId,
    required this.model,
    required this.createdAt,
    this.favorite = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'providerId': providerId,
        'model': model,
        'createdAt': createdAt.toIso8601String(),
        'favorite': favorite,
      };

  factory HistoryEntry.fromJson(Map<String, dynamic> json) => HistoryEntry(
        id: json['id'] as String,
        text: json['text'] as String,
        providerId: json['providerId'] as String,
        model: json['model'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        favorite: json['favorite'] as bool? ?? false,
      );
}
