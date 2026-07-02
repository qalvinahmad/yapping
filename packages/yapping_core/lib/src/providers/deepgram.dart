import 'package:http/http.dart' as http;

import '../internal.dart';
import '../types.dart';

const deepgramModels = [
  ModelOption(
    id: 'nova-3',
    name: 'Nova-3',
    description: 'Best general ASR, noisy/multi-speaker audio',
  ),
  ModelOption(
    id: 'nova-2',
    name: 'Nova-2',
    description: 'Wider language coverage, filler words',
  ),
  ModelOption(
    id: 'flux',
    name: 'Flux',
    description: 'Streaming model, English only',
  ),
];

/// UI id → API id mapping (from the spec).
String _apiModelId(String modelId) =>
    modelId == 'flux' ? 'flux-general-en' : modelId;

/// POST https://api.deepgram.com/v1/listen with the raw audio bytes as body.
class DeepgramStt implements SttProvider {
  final String? apiKey;
  final String defaultModel;

  const DeepgramStt({this.apiKey, this.defaultModel = 'nova-3'});

  @override
  String get id => 'deepgram';

  @override
  String get displayName => 'Deepgram';

  @override
  bool get isConfigured => apiKey?.isNotEmpty ?? false;

  @override
  Future<TranscriptionResult> transcribe(TranscriptionRequest request) async {
    if (!isConfigured) {
      throw TranscriptionException(
        TranscriptionErrorCode.missingApiKey,
        'Deepgram API key not set',
        providerId: id,
      );
    }

    final model = request.model ?? defaultModel;
    final params = <String, String>{
      'model': _apiModelId(model),
      'smart_format': 'true',
      if (request.language != 'auto') 'language': request.language,
    };

    final httpRequest = http.Request(
      'POST',
      Uri.https('api.deepgram.com', '/v1/listen', params),
    )
      ..headers['Authorization'] = 'Token $apiKey'
      ..headers['Content-Type'] = request.audio.mimeType
      ..bodyBytes = await audioBytes(request.audio);

    final stopwatch = Stopwatch()..start();
    final json = await sendForJson(httpRequest, id);

    final results = json['results'] as Map<String, dynamic>?;
    final channels = results?['channels'] as List<dynamic>?;
    final alternatives =
        (channels?.firstOrNull as Map<String, dynamic>?)?['alternatives']
            as List<dynamic>?;
    final transcript =
        (alternatives?.firstOrNull as Map<String, dynamic>?)?['transcript'];

    return TranscriptionResult(
      text: requireText(transcript, id),
      providerId: id,
      model: model,
      elapsedMs: stopwatch.elapsedMilliseconds,
    );
  }
}
