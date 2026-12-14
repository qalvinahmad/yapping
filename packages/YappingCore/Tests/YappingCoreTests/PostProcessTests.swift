import XCTest

@testable import YappingCore

final class PostProcessTests: XCTestCase {
    // Shared fixtures from spec/provider-contract.md — must match TS and Dart.
    func testRemoveFillerWordsStripsAndTidies() {
        XCTAssertEqual(
            removeFillerWords("um, I think, uh, this works, hmm"),
            "I think, this works")
    }

    func testKeepsFillerSubstringsInsideRealWords() {
        XCTAssertEqual(
            removeFillerWords("the summer drummer hummed"),
            "the summer drummer hummed")
    }

    func testSupportsExtraFillers() {
        XCTAssertEqual(
            removeFillerWords("anu saya mau makan", extraFillers: ["anu"]),
            "saya mau makan")
    }

    func testCollapsesDoubledSpaces() {
        XCTAssertEqual(removeFillerWords("hello um world"), "hello world")
    }

    func testDictionaryReplacesWholeWordsCaseInsensitively() {
        XCTAssertEqual(
            applyDictionary("send to jon", rules: [.init(from: "jon", to: "John")]),
            "send to John")
    }

    func testDictionaryDoesNotReplaceSubstrings() {
        XCTAssertEqual(
            applyDictionary("jonathan and jon", rules: [.init(from: "jon", to: "John")]),
            "jonathan and John")
    }

    func testDictionaryHandlesRegexMetacharacters() {
        XCTAssertEqual(
            applyDictionary("use c++ here", rules: [.init(from: "c++", to: "C++")]),
            "use C++ here")
    }

    func testPostProcessRunsPipelineInOrder() async throws {
        final class FakeLlm: CleanupLlm, @unchecked Sendable {
            var calls: [String] = []
            func cleanup(_ text: String, model: String?) async throws -> String {
                calls.append(text)
                return text + "."
            }
        }
        let llm = FakeLlm()
        let result = try await postProcess(
            "um send to jon",
            dictionary: [.init(from: "jon", to: "John")],
            llm: llm)
        XCTAssertEqual(result, "send to John.")
        XCTAssertEqual(llm.calls, ["send to John"])
    }

    func testPostProcessWithoutLlmIsOffline() async throws {
        let result = try await postProcess("uh hello")
        XCTAssertEqual(result, "hello")
    }

    func testIndonesianFillers() {
        XCTAssertEqual(removeFillerWords("ehm, saya eee mau pulang"), "saya mau pulang")
    }

    func testFailedOrEmptyCleanupKeepsTheDictation() async throws {
        struct Broken: CleanupLlm {
            let reply: String?
            func cleanup(_: String, model _: String?) async throws -> String {
                guard let reply else { throw TranscriptionError.api(statusCode: 500, message: "") }
                return reply
            }
        }
        let failed = try await postProcess("um hello", llm: Broken(reply: nil))
        XCTAssertEqual(failed, "hello")
        let empty = try await postProcess("um hello", llm: Broken(reply: " "))
        XCTAssertEqual(empty, "hello")
    }
}
