import 'package:whisper_ggml/whisper_ggml.dart';
import 'package:yapping_core/yapping_core.dart';

import 'settings_store.dart';

WhisperModel _toWhisperModel(LocalModelChoice choice) => switch (choice) {
      LocalModelChoice.tiny => WhisperModel.tiny,
      LocalModelChoice.base => WhisperModel.base,
      LocalModelChoice.small => WhisperModel.small,
    };

/// On-device whisper.cpp via the whisper_ggml FFI plugin — runs on Android,
/// iOS, macOS, Windows, and Linux. The ggml model is downloaded from
/// HuggingFace on first use and cached in the app's support directory.
class LocalWhisperStt implements SttProvider {
  final LocalModelChoice modelChoice;
  final void Function(String status)? onStatus;

  final WhisperController _controller = WhisperController();

  LocalWhisperStt(this.modelChoice, {this.onStatus});

  @override
  String get id => 'local';

  @override
  String get displayName => 'Local (on-device Whisper)';

  @override
  bool get isConfigured => true;

  @override
  Future<TranscriptionResult> transcribe(TranscriptionRequest request) async {
    final path = request.audio.filePath;
    if (path == null) {
      throw const TranscriptionException(
        TranscriptionErrorCode.invalidResponse,
        'Local whisper needs a file path input',
        providerId: 'local',
      );
    }

    final model = _toWhisperModel(modelChoice);
    onStatus?.call('Preparing model (first run downloads it)…');
    await _controller.downloadModel(model);

    onStatus?.call('Transcribing on-device…');
    final stopwatch = Stopwatch()..start();
    final result = await _controller.transcribe(
      model: model,
      audioPath: path,
      lang: request.language == 'auto' ? 'auto' : request.language,
    );

    final text = result?.transcription.text.trim();
    if (text == null || text.isEmpty) {
      throw const TranscriptionException(
        TranscriptionErrorCode.emptyTranscription,
        'On-device whisper returned no text',
        providerId: 'local',
      );
    }

    return TranscriptionResult(
      text: text,
      providerId: 'local',
      model: model.modelName,
      elapsedMs: stopwatch.elapsedMilliseconds,
    );
  }
}
