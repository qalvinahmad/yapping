import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'types.dart';

/// Resolve an [AudioSource] to raw bytes.
Future<Uint8List> audioBytes(AudioSource audio) async {
  if (audio.bytes != null) return audio.bytes!;
  try {
    return await File(audio.filePath!).readAsBytes();
  } on IOException catch (e) {
    throw TranscriptionException(
      TranscriptionErrorCode.invalidResponse,
      'Could not read audio file at ${audio.filePath}: $e',
    );
  }
}

/// OpenRouter input_audio accepts only wav or mp3.
String openRouterAudioFormat(String mimeType) {
  final normalized = mimeType.toLowerCase();
  if (normalized.contains('mp3') || normalized.contains('mpeg')) return 'mp3';
  return 'wav';
}

/// Send a request and map failures onto the spec's error taxonomy.
Future<Map<String, dynamic>> sendForJson(
  http.BaseRequest request,
  String providerId,
) async {
  http.Response response;
  try {
    final streamed = await request.send();
    response = await http.Response.fromStream(streamed);
  } on TimeoutException {
    rethrow;
  } catch (e) {
    throw TranscriptionException(
      TranscriptionErrorCode.network,
      '$providerId network error: $e',
      providerId: providerId,
    );
  }

  if (response.statusCode < 200 || response.statusCode >= 300) {
    final detail = response.body.length > 500
        ? response.body.substring(0, 500)
        : response.body;
    throw TranscriptionException(
      TranscriptionErrorCode.api,
      '$providerId API error ${response.statusCode}: $detail',
      statusCode: response.statusCode,
      providerId: providerId,
    );
  }

  try {
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  } catch (e) {
    throw TranscriptionException(
      TranscriptionErrorCode.invalidResponse,
      '$providerId returned unparseable JSON',
      providerId: providerId,
    );
  }
}

String requireText(Object? value, String providerId) {
  if (value is! String) {
    throw TranscriptionException(
      TranscriptionErrorCode.invalidResponse,
      '$providerId response missing transcript text',
      providerId: providerId,
    );
  }
  final text = value.trim();
  if (text.isEmpty) {
    throw TranscriptionException(
      TranscriptionErrorCode.emptyTranscription,
      '$providerId returned empty text',
      providerId: providerId,
    );
  }
  return text;
}
