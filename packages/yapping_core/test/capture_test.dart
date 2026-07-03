import 'package:test/test.dart';
import 'package:yapping_core/yapping_core.dart';

// Shared fixtures from spec/capture-contract.md — must match TS and Swift suites.

const fixtureA =
    '{"items":[{"kind":"task","title":"Beli makanan kucing","due":"Jumat"},'
    '{"kind":"idea","title":"Startup pet tracker","tags":["startup"]}]}';

const fixtureB =
    'Here you go:\n```json\n{"items":[{"kind":"task","title":"Beli kopi"}]}\n```';

const fixtureC =
    '{"items":[{"kind":"grocery","title":"Susu"},{"kind":"task","title":""}]}';

class _FakeLlm implements IntentLlm {
  final String reply;
  final calls = <String>[];

  _FakeLlm(this.reply);

  @override
  Future<String> complete(String system, String user, {String? model}) async {
    calls.add(user);
    return reply;
  }
}

void main() {
  test('fixture A: plain JSON with two items', () {
    final items = parseCaptureJson(fixtureA);
    expect(items, hasLength(2));
    expect(items[0].kind, CapturedKind.task);
    expect(items[0].title, 'Beli makanan kucing');
    expect(items[0].due, 'Jumat');
    expect(items[1].kind, CapturedKind.idea);
    expect(items[1].tags, ['startup']);
  });

  test('fixture B: markdown fences and prose are stripped', () {
    final items = parseCaptureJson(fixtureB);
    expect(items, hasLength(1));
    expect(items[0].kind, CapturedKind.task);
    expect(items[0].title, 'Beli kopi');
  });

  test('fixture C: unknown kind coerces to note, empty title dropped', () {
    final items = parseCaptureJson(fixtureC);
    expect(items, hasLength(1));
    expect(items[0].kind, CapturedKind.note);
    expect(items[0].title, 'Susu');
  });

  test('fixture D: non-JSON reply throws invalid_response', () {
    expect(
      () => parseCaptureJson('not json at all'),
      throwsA(isA<TranscriptionException>().having(
        (e) => e.code,
        'code',
        TranscriptionErrorCode.invalidResponse,
      )),
    );
  });

  test('missing items array throws invalid_response', () {
    expect(
      () => parseCaptureJson('{"foo": 1}'),
      throwsA(isA<TranscriptionException>().having(
        (e) => e.code,
        'code',
        TranscriptionErrorCode.invalidResponse,
      )),
    );
  });

  test('invalid priority omitted, tags default to []', () {
    final items = parseCaptureJson(
      '{"items":[{"kind":"task","title":"X","priority":"urgent","tags":"nope"}]}',
    );
    expect(items[0].priority, isNull);
    expect(items[0].tags, isEmpty);
  });

  test('extractIntents skips the LLM for empty text', () async {
    final llm = _FakeLlm(fixtureA);
    expect(await extractIntents('   ', llm), isEmpty);
    expect(llm.calls, isEmpty);
  });

  test('extractIntents sends transcript and parses reply', () async {
    final llm = _FakeLlm(fixtureA);
    final items = await extractIntents('besok beli makanan kucing', llm);
    expect(items, hasLength(2));
    expect(llm.calls, ['besok beli makanan kucing']);
  });

  test('CapturedItem JSON round-trip', () {
    const item = CapturedItem(
      kind: CapturedKind.task,
      title: 'Beli domain',
      due: 'minggu depan',
      project: 'Donate Streamer',
      tags: ['startup'],
      priority: CapturedPriority.high,
    );
    final restored = CapturedItem.fromJson(item.toJson());
    expect(restored.kind, item.kind);
    expect(restored.title, item.title);
    expect(restored.due, item.due);
    expect(restored.project, item.project);
    expect(restored.tags, item.tags);
    expect(restored.priority, item.priority);
  });
}
