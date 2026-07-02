import 'dart:async';

import 'types.dart';

/// Per-attempt timeout default, from the spec (OpenWispher's value).
const defaultTimeout = Duration(seconds: 8);

Future<TranscriptionResult> _attemptWithTimeout(
  SttProvider provider,
  TranscriptionRequest request,
  Duration timeout,
) async {
  try {
    return await provider.transcribe(request).timeout(timeout);
  } on TimeoutException {
    throw TranscriptionException(
      TranscriptionErrorCode.timeout,
      '${provider.displayName} did not respond in time',
      providerId: provider.id,
    );
  }
}

/// Try the primary provider; on a retryable failure (timeout / 429 / 5xx /
/// network), retry once through the configured fallback provider.
Future<TranscriptionResult> transcribeWithFallback(
  TranscriptionRequest request, {
  required SttProvider primary,
  SttProvider? fallback,
  Duration timeout = defaultTimeout,
}) async {
  try {
    return await _attemptWithTimeout(primary, request, timeout);
  } on TranscriptionException catch (e) {
    final canFallback =
        e.shouldTryFallback && fallback != null && fallback.isConfigured;
    if (!canFallback) rethrow;
    return _attemptWithTimeout(fallback, request, timeout);
  }
}
