import 'package:http/http.dart' as http;

import '../internal.dart';
import '../types.dart';

const elevenLabsModels = [
  ModelOption(
    id: 'scribe_v2',
    name: 'Scribe v2',
    description: 'Latest speech recognition model',
  ),
  ModelOption(
    id: 'scribe_v1',
    name: 'Scribe v1',
    description: 'Previous generation',
  ),
];

/// POST https://api.elevenlabs.io/v1/speech-to-text (multipart).
class ElevenLabsStt implements SttProvider {
  final String? apiKey;
  final String defaultModel;

  const ElevenLabsStt({this.apiKey, this.defaultModel = 'scribe_v2'});

  @override
  String get id => 'elevenlabs';

  @override
  String get displayName => 'ElevenLabs';

  @override
  bool get isConfigured => apiKey?.isNotEmpty ?? false;

  @override
  Future<TranscriptionResult> transcribe(TranscriptionRequest request) async {
    if (!isConfigured) {
      throw TranscriptionException(
        TranscriptionErrorCode.missingApiKey,
        'ElevenLabs API key not set',
        providerId: id,
      );
    }

    final model = request.model ?? defaultModel;
    final multipart = http.MultipartRequest(
      'POST',
      Uri.parse('https://api.elevenlabs.io/v1/speech-to-text'),
    )..headers['xi-api-key'] = apiKey!;
    multipart.files.add(http.MultipartFile.fromBytes(
      'file',
      await audioBytes(request.audio),
      filename: request.audio.fileName,
    ));
    multipart.fields['model_id'] = model;
    if (request.language != 'auto') {
      multipart.fields['language_code'] = request.language;
    }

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
