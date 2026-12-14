import XCTest

@testable import YappingCore

// Shared fixtures from spec/memory-action-contract.md.
// now = 2026-07-03T10:00 local, a Friday.
private let calendar = Calendar(identifier: .gregorian)

private func makeDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0)
    -> Date
{
    calendar.date(
        from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

private let now = makeDate(2026, 7, 3, 10, 0)

final class MemoryTests: XCTestCase {
    func testCosineSimilarityBasics() {
        XCTAssertEqual(cosineSimilarity([1, 0], [1, 0]), 1)
        XCTAssertEqual(cosineSimilarity([1, 0], [0, 1]), 0)
        XCTAssertEqual(cosineSimilarity([1, 0], []), 0)
    }

    func testFindRelatedRanksAboveThresholdAndLimits() {
        let related = findRelated(
            [1, 0, 0],
            [
                VectorCandidate(id: "a", vector: [1, 0, 0]),
                VectorCandidate(id: "b", vector: [0.8, 0.6, 0]),
                VectorCandidate(id: "c", vector: [0, 1, 0]),
            ],
            threshold: 0.6, limit: 3)
        XCTAssertEqual(related.map { $0.id }, ["a", "b"])
        XCTAssertEqual(related[0].score, 1, accuracy: 1e-9)
        XCTAssertEqual(related[1].score, 0.8, accuracy: 1e-9)
    }

    func testResolveSpokenDateBesok() {
        let resolved = resolveSpokenDate("besok", now)
        XCTAssertEqual(calendar.component(.day, from: resolved!.date), 4)
        XCTAssertFalse(resolved!.hasTime)
    }

    func testResolveSpokenDateJumatIsNextFriday() {
        let resolved = resolveSpokenDate("Jumat", now)
        XCTAssertEqual(calendar.component(.day, from: resolved!.date), 10)
    }

    func testResolveSpokenDateTomorrow1500() {
        let resolved = resolveSpokenDate("tomorrow 15:00", now)
        XCTAssertEqual(calendar.component(.day, from: resolved!.date), 4)
        XCTAssertEqual(calendar.component(.hour, from: resolved!.date), 15)
        XCTAssertTrue(resolved!.hasTime)
    }

    func testResolveSpokenDateJam3Sore() {
        let resolved = resolveSpokenDate("jam 3 sore", now)
        XCTAssertEqual(calendar.component(.day, from: resolved!.date), 3)
        XCTAssertEqual(calendar.component(.hour, from: resolved!.date), 15)
        XCTAssertTrue(resolved!.hasTime)
    }

    func testResolveSpokenDateUnparseableReturnsNil() {
        XCTAssertNil(resolveSpokenDate("kapan-kapan", now))
    }

    func testPlanActionTaskWithDueBesokBecomesReminderTomorrow() {
        let action = planAction(
            CapturedItem(kind: .task, title: "Beli makanan kucing", due: "besok"), now)
        XCTAssertEqual(action?.type, .reminder)
        XCTAssertEqual(calendar.component(.day, from: action!.start), 4)
    }

    func testPlanActionIdeaHasNoAction() {
        XCTAssertNil(planAction(CapturedItem(kind: .idea, title: "Pet tracker"), now))
    }

    func testPlanActionNoDueDefaultsToTomorrow0900() {
        let action = planAction(CapturedItem(kind: .reminder, title: "X"), now)
        XCTAssertEqual(calendar.component(.day, from: action!.start), 4)
        XCTAssertEqual(calendar.component(.hour, from: action!.start), 9)
    }

    func testGoogleCalendarUrlFixture() {
        let url = buildGoogleCalendarURL("Standup", makeDate(2026, 7, 4, 15, 0), true)
        XCTAssertTrue(url.contains("text=Standup"))
        XCTAssertTrue(
            url.contains("dates=20260704T150000%2F20260704T160000")
                || url.contains("dates=20260704T150000/20260704T160000"))
    }

    func testMailtoUrlFixture() {
        XCTAssertEqual(
            buildMailtoURL("Proposal AI", "Halo Pak Budi"),
            "mailto:?subject=Proposal%20AI&body=Halo%20Pak%20Budi")
    }

    func testIcsEventIsDeterministicAndCRLFTerminated() {
        let ics = buildICSEvent(
            "Standup", makeDate(2026, 7, 4, 15, 0), true, uid: "uid-1",
            stamp: makeDate(2026, 7, 3, 10, 0))
        XCTAssertTrue(ics.hasPrefix("BEGIN:VCALENDAR\r\n"))
        XCTAssertTrue(ics.contains("DTSTART:20260704T150000\r\n"))
        XCTAssertTrue(ics.contains("DTEND:20260704T160000\r\n"))
        XCTAssertTrue(ics.contains("SUMMARY:Standup\r\n"))
        XCTAssertTrue(ics.hasSuffix("END:VCALENDAR\r\n"))
    }

    func testSpokenTimePeriods() {
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2026, month: 7, day: 3, hour: 10))!
        let cases: [(String, Int, Int, Int)] = [
            ("jam 3 siang", 3, 15, 0),
            ("jam 3.30 sore", 3, 15, 30),
            ("jam setengah 4 sore", 3, 15, 30),
            ("jam 2 malam", 3, 2, 0),
            ("jam 12 malam", 4, 0, 0),
            ("3:30 pm", 3, 15, 30),
            ("pukul 15.00", 3, 15, 0),
        ]
        for (phrase, day, hour, minute) in cases {
            let resolved = resolveSpokenDate(phrase, now)
            let parts = resolved.map {
                calendar.dateComponents([.day, .hour, .minute], from: $0.date)
            }
            XCTAssertEqual(parts?.day, day, phrase)
            XCTAssertEqual(parts?.hour, hour, phrase)
            XCTAssertEqual(parts?.minute, minute, phrase)
            XCTAssertEqual(resolved?.hasTime, true, phrase)
        }
    }
}
