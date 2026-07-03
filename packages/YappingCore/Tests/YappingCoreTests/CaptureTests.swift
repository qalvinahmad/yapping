import XCTest

@testable import YappingCore

// Shared fixtures from spec/capture-contract.md — must match TS and Dart suites.

private let fixtureA = """
    {"items":[{"kind":"task","title":"Beli makanan kucing","due":"Jumat"},\
    {"kind":"idea","title":"Startup pet tracker","tags":["startup"]}]}
    """

private let fixtureB = """
    Here you go:
    ```json
    {"items":[{"kind":"task","title":"Beli kopi"}]}
    ```
    """

private let fixtureC = """
    {"items":[{"kind":"grocery","title":"Susu"},{"kind":"task","title":""}]}
    """

private final class FakeLlm: IntentLlm, @unchecked Sendable {
    let reply: String
    var calls: [String] = []

    init(_ reply: String) { self.reply = reply }

    func complete(system: String, user: String, model: String?) async throws -> String {
        calls.append(user)
        return reply
    }
}

final class CaptureTests: XCTestCase {
    func testFixtureAPlainJSONWithTwoItems() throws {
        let items = try parseCaptureJSON(fixtureA)
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items[0].kind, .task)
        XCTAssertEqual(items[0].title, "Beli makanan kucing")
        XCTAssertEqual(items[0].due, "Jumat")
        XCTAssertEqual(items[1].kind, .idea)
        XCTAssertEqual(items[1].tags, ["startup"])
    }

    func testFixtureBFencesAndProseStripped() throws {
        let items = try parseCaptureJSON(fixtureB)
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].kind, .task)
        XCTAssertEqual(items[0].title, "Beli kopi")
    }

    func testFixtureCUnknownKindCoercesEmptyTitleDropped() throws {
        let items = try parseCaptureJSON(fixtureC)
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].kind, .note)
        XCTAssertEqual(items[0].title, "Susu")
    }

    func testFixtureDNonJSONThrowsInvalidResponse() {
        XCTAssertThrowsError(try parseCaptureJSON("not json at all")) { error in
            guard case TranscriptionError.invalidResponse = error else {
                return XCTFail("wrong error: \(error)")
            }
        }
    }

    func testMissingItemsArrayThrows() {
        XCTAssertThrowsError(try parseCaptureJSON("{\"foo\": 1}")) { error in
            guard case TranscriptionError.invalidResponse = error else {
                return XCTFail("wrong error: \(error)")
            }
        }
    }

    func testInvalidPriorityOmittedTagsDefaultEmpty() throws {
        let items = try parseCaptureJSON(
            "{\"items\":[{\"kind\":\"task\",\"title\":\"X\",\"priority\":\"urgent\",\"tags\":\"nope\"}]}"
        )
        XCTAssertNil(items[0].priority)
        XCTAssertEqual(items[0].tags, [])
    }

    func testExtractIntentsSkipsLlmForEmptyText() async throws {
        let llm = FakeLlm(fixtureA)
        let items = try await extractIntents("   ", llm: llm)
        XCTAssertTrue(items.isEmpty)
        XCTAssertTrue(llm.calls.isEmpty)
    }

    func testExtractIntentsSendsTranscriptAndParses() async throws {
        let llm = FakeLlm(fixtureA)
        let items = try await extractIntents("besok beli makanan kucing", llm: llm)
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(llm.calls, ["besok beli makanan kucing"])
    }

    func testCapturedItemCodableRoundTrip() throws {
        let item = CapturedItem(
            kind: .task,
            title: "Beli domain",
            due: "minggu depan",
            project: "Donate Streamer",
            tags: ["startup"],
            priority: .high)
        let data = try JSONEncoder().encode(item)
        let restored = try JSONDecoder().decode(CapturedItem.self, from: data)
        XCTAssertEqual(restored, item)
    }
}
