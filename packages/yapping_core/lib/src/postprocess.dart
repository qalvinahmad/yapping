import 'types.dart';

/// Standalone disfluencies stripped by default (word-boundary, case-insensitive).
const defaultFillerWords = [
  'uh',
  'uhh',
  'um',
  'umm',
  'er',
  'err',
  'hmm',
  'mmm',
  'ehm',
  'emm',
  'eee',
];

/// Remove filler words and tidy the leftover punctuation gaps
/// (", ," / doubled spaces / leading commas).
String removeFillerWords(String text, {List<String> extraFillers = const []}) {
  final fillers = [...defaultFillerWords, ...extraFillers]
      .where((f) => f.trim().isNotEmpty)
      .map(RegExp.escape)
      .toList();
  if (fillers.isEmpty) return text.trim();

  final pattern = RegExp(
    '\\b(?:${fillers.join('|')})\\b[,.]?\\s*',
    caseSensitive: false,
  );
  return text
      .replaceAll(pattern, '')
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .replaceAllMapped(RegExp(r'\s+([,.!?;:])'), (m) => m[1]!)
      .replaceAllMapped(RegExp(r'([,.!?;:])[,;]+'), (m) => m[1]!)
      .replaceAll(RegExp(r'^[\s,.;:]+'), '')
      .replaceAll(RegExp(r'[\s,;]+$'), '')
      .trim();
}

/// Apply the user's personal dictionary: whole-word, case-insensitive,
/// first match wins.
String applyDictionary(String text, List<DictionaryRule> rules) {
  var result = text;
  for (final rule in rules) {
    final from = rule.from.trim();
    if (from.isEmpty) continue;
    // \b only works next to word characters; drop it when the rule's edge
    // is punctuation (e.g. "c++") so those rules still match.
    final lead = RegExp(r'^\w').hasMatch(from) ? r'\b' : '';
    final tail = RegExp(r'\w$').hasMatch(from) ? r'\b' : '';
    final pattern = RegExp(
      '$lead${RegExp.escape(from)}$tail',
      caseSensitive: false,
    );
    result = result.replaceAll(pattern, rule.to);
  }
  return result;
}

/// An LLM that can polish dictation text (e.g. OpenRouterClient).
abstract interface class CleanupLlm {
  Future<String> cleanup(String text, {String? model});
}

/// Pipeline order is fixed by the spec: fillers → dictionary → optional LLM.
Future<String> postProcess(
  String text, {
  List<String> extraFillers = const [],
  List<DictionaryRule> dictionary = const [],
  CleanupLlm? llm,
  String? llmModel,
}) async {
  var result = removeFillerWords(text, extraFillers: extraFillers);
  result = applyDictionary(result, dictionary);
  if (llm != null && result.isNotEmpty) {
    try {
      final cleaned = (await llm.cleanup(result, model: llmModel)).trim();
      if (cleaned.isNotEmpty) result = cleaned;
    } on Exception {
      // Best-effort: a failed polish must never lose the dictation.
    }
  }
  return result;
}
