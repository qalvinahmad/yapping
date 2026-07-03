import XCTest

@testable import YappingCore

private struct FakeProvider: SttProvider {
    let id: String
    var configured = true
    let behavior: @Sendable () async throws -> TranscriptionResult

    var displayName: String { id }
    var isConfigured: Bool { configured }

    func transcribe(_ request: TranscriptionRequest) async throws -> TranscriptionResult {
        try await behavior()
    }
}

private func ok(_ id: String) -> TranscriptionResult {
    .init(text: "from \(id)", providerID: id, model: "m", elapsedMs: 1)
}

private let request = TranscriptionRequest(
    audio: .data(Data([0, 0, 0]), fileName: "a.wav", mimeType: "audio/wav"))

final class FallbackTests: XCTestCase {
    // Shared fixture: api/429 → fallback used.
    func testFallsBackOn429() async throws {
        let primary = FakeProvider(id: "primary") {
            throw TranscriptionError.api(statusCode: 429, message: "rate limited")
        }
        let fallback = FakeProvider(id: "fallback") { ok("fallback") }
        let result = try await transcribeWithFallback(
            request, primary: primary, fallback: fallback)
        XCTAssertEqual(result.providerID, "fallback")
    }

    func testFallsBackOn500AndNetwork() async throws {
        let errors: [TranscriptionError] = [
            .api(statusCode: 500, message: "server"),
            .network("offline"),
        ]
        for error in errors {
            let primary = FakeProvider(id: "primary") { throw error }
            let fallback = FakeProvider(id: "fallback") { ok("fallback") }
            let result = try await transcribeWithFallback(
                request, primary: primary, fallback: fallback)
            XCTAssertEqual(result.providerID, "fallback")
        }
    }

    // Shared fixture: api/401 → no fallback, error surfaces.
    func testDoesNotFallBackOn401() async {
        let primary = FakeProvider(id: "primary") {
            throw TranscriptionError.api(statusCode: 401, message: "bad key")
        }
        let fallback = FakeProvider(id: "fallback") { ok("fallback") }
        do {
            _ = try await transcribeWithFallback(request, primary: primary, fallback: fallback)
            XCTFail("expected error")
        } catch let error as TranscriptionError {
            guard case let .api(statusCode, _) = error else {
                return XCTFail("wrong error: \(error)")
            }
            XCTAssertEqual(statusCode, 401)
        } catch {
            XCTFail("wrong error type: \(error)")
        }
    }

    func testDoesNotFallBackOnNonRetryableCodes() async {
        let errors: [TranscriptionError] = [
            .emptyTranscription(provider: "primary"),
            .missingAPIKey(provider: "primary"),
        ]
        for thrown in errors {
            let primary = FakeProvider(id: "primary") { throw thrown }
            let fallback = FakeProvider(id: "fallback") { ok("fallback") }
            do {
                _ = try await transcribeWithFallback(
                    request, primary: primary, fallback: fallback)
                XCTFail("expected error")
            } catch let error as TranscriptionError {
                XCTAssertFalse(error.shouldTryFallback)
            } catch {
                XCTFail("wrong error type: \(error)")
            }
        }
    }

    // Shared fixture: primary slower than timeout → fallback result returned.
    func testPrimaryTimeoutTriggersFallback() async throws {
        let primary = FakeProvider(id: "primary") {
            try await Task.sleep(nanoseconds: 10_000_000_000)
            return ok("primary")
        }
        let fallback = FakeProvider(id: "fallback") { ok("fallback") }
        let result = try await transcribeWithFallback(
            request, primary: primary, fallback: fallback, timeoutSeconds: 0.05)
        XCTAssertEqual(result.providerID, "fallback")
    }

    func testUnconfiguredFallbackIsNotUsed() async {
        let primary = FakeProvider(id: "primary") {
            throw TranscriptionError.network("offline")
        }
        let fallback = FakeProvider(id: "fallback", configured: false) { ok("fallback") }
        do {
            _ = try await transcribeWithFallback(request, primary: primary, fallback: fallback)
            XCTFail("expected error")
        } catch let error as TranscriptionError {
            guard case .network = error else { return XCTFail("wrong error: \(error)") }
        } catch {
            XCTFail("wrong error type: \(error)")
        }
    }

    func testFallbackErrorsPropagate() async {
        let primary = FakeProvider(id: "primary") {
            throw TranscriptionError.timeout(provider: "primary")
        }
        let fallback = FakeProvider(id: "fallback") {
            throw TranscriptionError.api(statusCode: 503, message: "also down")
        }
        do {
            _ = try await transcribeWithFallback(request, primary: primary, fallback: fallback)
            XCTFail("expected error")
        } catch let error as TranscriptionError {
            guard case let .api(statusCode, _) = error else {
                return XCTFail("wrong error: \(error)")
            }
            XCTAssertEqual(statusCode, 503)
        } catch {
            XCTFail("wrong error type: \(error)")
        }
    }
}
