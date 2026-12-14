import 'package:test/test.dart';
import 'package:yapping_core/yapping_core.dart';

// Shared fixtures from spec/memory-action-contract.md.
// now = 2026-07-03T10:00 local, a Friday.
final now = DateTime(2026, 7, 3, 10);

void main() {
  test('cosine similarity basics', () {
    expect(cosineSimilarity([1, 0], [1, 0]), 1);
    expect(cosineSimilarity([1, 0], [0, 1]), 0);
    expect(cosineSimilarity([1, 0], []), 0);
  });

  test('findRelated ranks above threshold and limits', () {
    final related = findRelated(
      [1, 0, 0],
      const [
        VectorCandidate(id: 'a', vector: [1, 0, 0]),
        VectorCandidate(id: 'b', vector: [0.8, 0.6, 0]),
        VectorCandidate(id: 'c', vector: [0, 1, 0]),
      ],
    );
    expect(related.map((r) => r.id), ['a', 'b']);
    expect(related[0].score, closeTo(1, 1e-9));
    expect(related[1].score, closeTo(0.8, 1e-9));
  });

  test('resolveSpokenDate: besok', () {
    final resolved = resolveSpokenDate('besok', now);
    expect(resolved?.date.day, 4);
    expect(resolved?.hasTime, false);
  });

  test('resolveSpokenDate: Jumat is next Friday, not today', () {
    expect(resolveSpokenDate('Jumat', now)?.date.day, 10);
  });

  test('resolveSpokenDate: tomorrow 15:00', () {
    final resolved = resolveSpokenDate('tomorrow 15:00', now);
    expect(resolved?.date.day, 4);
    expect(resolved?.date.hour, 15);
    expect(resolved?.hasTime, true);
  });

  test('resolveSpokenDate: jam 3 sore', () {
    final resolved = resolveSpokenDate('jam 3 sore', now);
    expect(resolved?.date.day, 3);
    expect(resolved?.date.hour, 15);
    expect(resolved?.hasTime, true);
  });

  test('resolveSpokenDate: unparseable returns null', () {
    expect(resolveSpokenDate('kapan-kapan', now), isNull);
  });

  test('planAction: task with due besok becomes reminder tomorrow', () {
    final action = planAction(
      const CapturedItem(kind: CapturedKind.task, title: 'Beli makanan kucing', due: 'besok'),
      now,
    );
    expect(action?.type, PlannedActionType.reminder);
    expect(action?.start.day, 4);
  });

  test('planAction: idea has no action', () {
    expect(
      planAction(const CapturedItem(kind: CapturedKind.idea, title: 'Pet tracker'), now),
      isNull,
    );
  });

  test('planAction: no due defaults to tomorrow 09:00', () {
    final action = planAction(
      const CapturedItem(kind: CapturedKind.reminder, title: 'X'),
      now,
    );
    expect(action?.start.day, 4);
    expect(action?.start.hour, 9);
  });

  test('google calendar url fixture', () {
    final url = buildGoogleCalendarUrl('Standup', DateTime(2026, 7, 4, 15), true);
    expect(url, contains('text=Standup'));
    expect(
      url.contains('dates=20260704T150000%2F20260704T160000') ||
          url.contains('dates=20260704T150000/20260704T160000'),
      isTrue,
    );
  });

  test('mailto url fixture', () {
    expect(
      buildMailtoUrl('Proposal AI', 'Halo Pak Budi'),
      'mailto:?subject=Proposal%20AI&body=Halo%20Pak%20Budi',
    );
  });

  test('ics event is deterministic and CRLF-terminated', () {
    final ics = buildIcsEvent(
      'Standup',
      DateTime(2026, 7, 4, 15),
      true,
      'uid-1',
      DateTime(2026, 7, 3, 10),
    );
    expect(ics, startsWith('BEGIN:VCALENDAR\r\n'));
    expect(ics, contains('DTSTART:20260704T150000\r\n'));
    expect(ics, contains('DTEND:20260704T160000\r\n'));
    expect(ics, contains('SUMMARY:Standup\r\n'));
    expect(ics, endsWith('END:VCALENDAR\r\n'));
  });

  test('spoken time periods', () {
    final cases = {
      'jam 3 siang': DateTime(2026, 7, 3, 15),
      'jam 3.30 sore': DateTime(2026, 7, 3, 15, 30),
      'jam setengah 4 sore': DateTime(2026, 7, 3, 15, 30),
      'jam 2 malam': DateTime(2026, 7, 3, 2),
      'jam 12 malam': DateTime(2026, 7, 4),
      '3:30 pm': DateTime(2026, 7, 3, 15, 30),
      'pukul 15.00': DateTime(2026, 7, 3, 15),
    };
    cases.forEach((phrase, expected) {
      final resolved = resolveSpokenDate(phrase, now);
      expect(resolved?.date, expected, reason: phrase);
      expect(resolved?.hasTime, isTrue, reason: phrase);
    });
  });
}
