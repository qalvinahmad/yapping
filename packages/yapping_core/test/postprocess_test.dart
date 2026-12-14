import 'package:test/test.dart';
import 'package:yapping_core/yapping_core.dart';

class _FakeLlm implements CleanupLlm {
  final calls = <String>[];

  @override
  Future<String> cleanup(String text, {String? model}) async {
    calls.add(text);
    return '$text.';
  }
}

void main() {
  // Shared fixtures from spec/provider-contract.md — must match the TS suite.
  test('removeFillerWords strips standalone fillers and tidies punctuation', () {
    expect(
      removeFillerWords('um, I think, uh, this works, hmm'),
      'I think, this works',
    );
  });

  test('removeFillerWords keeps filler substrings inside real words', () {
    expect(
      removeFillerWords('the summer drummer hummed'),
      'the summer drummer hummed',
    );
  });

  test('removeFillerWords supports extra fillers', () {
    expect(
      removeFillerWords('anu saya mau makan', extraFillers: ['anu']),
      'saya mau makan',
    );
  });

  test('removeFillerWords collapses doubled spaces', () {
    expect(removeFillerWords('hello um world'), 'hello world');
  });

  test('applyDictionary replaces whole words case-insensitively', () {
    expect(
      applyDictionary('send to jon', [DictionaryRule(from: 'jon', to: 'John')]),
      'send to John',
    );
  });

  test('applyDictionary does not replace substrings', () {
    expect(
      applyDictionary(
        'jonathan and jon',
        [DictionaryRule(from: 'jon', to: 'John')],
      ),
      'jonathan and John',
    );
  });

  test('applyDictionary handles regex metacharacters in rules', () {
    expect(
      applyDictionary('use c++ here', [DictionaryRule(from: 'c++', to: 'C++')]),
      'use C++ here',
    );
  });

  test('postProcess runs fillers then dictionary then llm in order', () async {
    final llm = _FakeLlm();
    final result = await postProcess(
      'um send to jon',
      dictionary: [DictionaryRule(from: 'jon', to: 'John')],
      llm: llm,
    );
    expect(result, 'send to John.');
    expect(llm.calls, ['send to John']);
  });

  test('postProcess without llm is fully offline', () async {
    expect(await postProcess('uh hello'), 'hello');
  });

  test('strips Indonesian fillers', () {
    expect(removeFillerWords('ehm, saya eee mau pulang'), 'saya mau pulang');
  });

  test('a failed or empty cleanup keeps the dictation', () async {
    expect(await postProcess('um hello', llm: _BrokenLlm(null)), 'hello');
    expect(await postProcess('um hello', llm: _BrokenLlm(' ')), 'hello');
  });
}

class _BrokenLlm implements CleanupLlm {
  _BrokenLlm(this.reply);

  final String? reply;

  @override
  Future<String> cleanup(String text, {String? model}) async =>
      reply ?? (throw Exception('500'));
}
