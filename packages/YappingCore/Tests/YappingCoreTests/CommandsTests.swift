import XCTest

@testable import YappingCore

// Shared fixtures from spec/commands-contract.md — must match TS and Dart suites.

final class CommandsTests: XCTestCase {
    func testTambahTugasBeliKopi() {
        XCTAssertEqual(matchVoiceCommand("tambah tugas beli kopi"), .addTask(title: "beli kopi"))
    }

    func testAddTaskBuyCoffee() {
        XCTAssertEqual(matchVoiceCommand("add task buy coffee"), .addTask(title: "buy coffee"))
    }

    func testTambahTugasColonAndCase() {
        XCTAssertEqual(
            matchVoiceCommand("Tambah Tugas: beli kopi"), .addTask(title: "beli kopi"))
    }

    func testCariCatatanFlutter() {
        XCTAssertEqual(matchVoiceCommand("cari catatan flutter"), .search(query: "flutter"))
    }

    func testSearchForFlutterNotes() {
        XCTAssertEqual(
            matchVoiceCommand("search for flutter notes"), .search(query: "flutter notes"))
    }

    func testRingkasDokumenIni() {
        XCTAssertEqual(matchVoiceCommand("ringkas dokumen ini"), .summarize)
    }

    func testSummarizeThis() {
        XCTAssertEqual(matchVoiceCommand("summarize this"), .summarize)
    }

    func testBesokBeliKopiIsNormalDictation() {
        XCTAssertNil(matchVoiceCommand("besok beli kopi"))
    }

    func testTambahTugasWithoutTitle() {
        XCTAssertNil(matchVoiceCommand("tambah tugas"))
    }

    func testEmptyOrWhitespace() {
        XCTAssertNil(matchVoiceCommand(""))
        XCTAssertNil(matchVoiceCommand("   "))
    }

    func testPunctuationAddedBySpeechEnginesIsIgnored() {
        XCTAssertEqual(matchVoiceCommand("Search for pet tracker."), .search(query: "pet tracker"))
        XCTAssertEqual(matchVoiceCommand("Add task, buy coffee."), .addTask(title: "buy coffee"))
        XCTAssertEqual(matchVoiceCommand("Add a task. Buy coffee."), .addTask(title: "Buy coffee"))
        XCTAssertEqual(matchVoiceCommand("Ringkas."), .summarize)
        XCTAssertNil(matchVoiceCommand("Tambah tugas."))
    }
}
