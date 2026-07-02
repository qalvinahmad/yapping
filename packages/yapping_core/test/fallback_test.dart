import 'dart:async';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:yapping_core/yapping_core.dart';

final _request = TranscriptionRequest(
  audio: AudioSource.bytes(
    Uint8List.fromList([0, 0, 0]),
    fileName: 'a.wav',
    mimeType: 'audio/wav',
  ),
);

class _FakeProvider implements SttProvider {
  @override
  final String id;
  final Future<TranscriptionResult> Function() behavior;
  final bool configured;

  _FakeProvider(this.id, this.behavior, {this.configured = true});

  @override
  String get displayName => id;

  @override
  bool get isConfigured => configured;

  @override
  Future<TranscriptionResult> transcribe(TranscriptionRequest request) =>
      behavior();
}

TranscriptionResult _ok(String id) => TranscriptionResult(
      text: 'from $id',
      providerId: id,
      model: 'm',
      elapsedMs: 1,
    );

void main() {
  // Shared fixture: api/429 → fallback used.
  test('falls back on HTTP 429', () async {
    final primary = _FakeProvider('primary', () async {
      throw const TranscriptionException(
        TranscriptionErrorCode.api,
        'rate limited',
        statusCode: 429,
      );
    });
    final fallback = _FakeProvider('fallback', () async => _ok('fallback'));
    final result = await transcribeWithFallback(
      _request,
      primary: primary,
      fallback: fallback,
    );
    expect(result.providerId, 'fallback');
  });

  test('falls back on HTTP 500 and network errors', () async {
    const errors = [
      TranscriptionException(TranscriptionErrorCode.api, 'server',
          statusCode: 500),
      TranscriptionException(TranscriptionErrorCode.network, 'offline'),
    ];
    for (final error in errors) {
      final primary = _FakeProvider('primary', () async => throw error);
      final fallback = _FakeProvider('fallback', () async => _ok('fallback'));
      final result = await transcribeWithFallback(
        _request,
        primary: primary,
        fallback: fallback,
      );
      expect(result.providerId, 'fallback');
    }
  });

  // Shared fixture: api/401 → no fallback, error surfaces.
  test('does not fall back on HTTP 401', () async {
    final primary = _FakeProvider('primary', () async {
      throw const TranscriptionException(
        TranscriptionErrorCode.api,
        'bad key',
        statusCode: 401,
      );
    });
    final fallback = _FakeProvider('fallback', () async => _ok('fallback'));
    await expectLater(
      transcribeWithFallback(_request, primary: primary, fallback: fallback),
      throwsA(isA<TranscriptionException>()
          .having((e) => e.statusCode, 'statusCode', 401)),
    );
  });

  test('does not fall back on empty transcription or missing key', () async {
    const codes = [
      TranscriptionErrorCode.emptyTranscription,
      TranscriptionErrorCode.missingApiKey,
    ];
    for (final code in codes) {
      final primary = _FakeProvider('primary', () async {
        throw TranscriptionException(code, code.name);
      });
      final fallback = _FakeProvider('fallback', () async => _ok('fallback'));
      await expectLater(
        transcribeWithFallback(_request, primary: primary, fallback: fallback),
        throwsA(
            isA<TranscriptionException>().having((e) => e.code, 'code', code)),
      );
    }
  });

  // Shared fixture: primary slower than timeout → fallback result returned.
  test('primary timeout triggers fallback', () async {
    final primary = _FakeProvider(
      'primary',
      () => Completer<TranscriptionResult>().future,
    );
    final fallback = _FakeProvider('fallback', () async => _ok('fallback'));
    final result = await transcribeWithFallback(
      _request,
      primary: primary,
      fallback: fallback,
      timeout: const Duration(milliseconds: 50),
    );
    expect(result.providerId, 'fallback');
  });

  test('unconfigured fallback is not used', () async {
    final primary = _FakeProvider('primary', () async {
      throw const TranscriptionException(
          TranscriptionErrorCode.network, 'offline');
    });
    final fallback = _FakeProvider(
      'fallback',
      () async => _ok('fallback'),
      configured: false,
    );
    await expectLater(
      transcribeWithFallback(_request, primary: primary, fallback: fallback),
      throwsA(isA<TranscriptionException>()
          .having((e) => e.code, 'code', TranscriptionErrorCode.network)),
    );
  });

  test('fallback errors propagate', () async {
    final primary = _FakeProvider('primary', () async {
      throw const TranscriptionException(TranscriptionErrorCode.timeout, 'slow');
    });
    final fallback = _FakeProvider('fallback', () async {
      throw const TranscriptionException(
        TranscriptionErrorCode.api,
        'also down',
        statusCode: 503,
      );
    });
    await expectLater(
      transcribeWithFallback(_request, primary: primary, fallback: fallback),
      throwsA(isA<TranscriptionException>()
          .having((e) => e.statusCode, 'statusCode', 503)),
    );
  });
}
