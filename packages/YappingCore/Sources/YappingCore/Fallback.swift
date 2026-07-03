import Foundation

/// Per-attempt timeout default, from the spec (OpenWispher's value).
public let defaultTimeoutSeconds: Double = 8

private func attemptWithTimeout(
    _ provider: any SttProvider,
    _ request: TranscriptionRequest,
    timeoutSeconds: Double
) async throws -> TranscriptionResult {
    try await withThrowingTaskGroup(of: TranscriptionResult.self) { group in
        group.addTask {
            try await provider.transcribe(request)
        }
        group.addTask {
            try await Task.sleep(nanoseconds: UInt64(timeoutSeconds * 1_000_000_000))
            throw TranscriptionError.timeout(provider: provider.displayName)
        }
        defer { group.cancelAll() }
        do {
            guard let result = try await group.next() else {
                throw TranscriptionError.timeout(provider: provider.displayName)
            }
            return result
        } catch is CancellationError {
            throw TranscriptionError.timeout(provider: provider.displayName)
        }
    }
}

/// Try the primary provider; on a retryable failure (timeout / 429 / 5xx /
/// network), retry once through the configured fallback provider.
public func transcribeWithFallback(
    _ request: TranscriptionRequest,
    primary: any SttProvider,
    fallback: (any SttProvider)? = nil,
    timeoutSeconds: Double = defaultTimeoutSeconds
) async throws -> TranscriptionResult {
    do {
        return try await attemptWithTimeout(primary, request, timeoutSeconds: timeoutSeconds)
    } catch let error as TranscriptionError {
        guard error.shouldTryFallback, let fallback, fallback.isConfigured else {
            throw error
        }
        return try await attemptWithTimeout(fallback, request, timeoutSeconds: timeoutSeconds)
    }
}
