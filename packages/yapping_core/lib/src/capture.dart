import 'dart:convert';

import 'prompts.dart';
import 'types.dart';

/// Capture Engine: cleaned transcript → structured intents.
/// Behavior is defined by spec/capture-contract.md — change the spec first.

enum CapturedKind { task, idea, reminder, journal, note, question, shopping, event }

enum CapturedPriority { low, medium, high }

class CapturedItem {
  final CapturedKind kind;
  final String title;
  final String? details;

  /// Date/time as spoken ("Jumat", "besok 15:00") — never computed.
  final String? due;
  final String? person;
  final String? project;
  final List<String> tags;
  final CapturedPriority? priority;

  /// Journal entries only.
  final String? mood;

  const CapturedItem({
    required this.kind,
    required this.title,
    this.details,
    this.due,
    this.person,
    this.project,
    this.tags = const [],
    this.priority,
    this.mood,
  });

  Map<String, dynamic> toJson() => {
        'kind': kind.name,
        'title': title,
        if (details != null) 'details': details,
        if (due != null) 'due': due,
        if (person != null) 'person': person,
        if (project != null) 'project': project,
        'tags': tags,
        if (priority != null) 'priority': priority!.name,
        if (mood != null) 'mood': mood,
      };

  factory CapturedItem.fromJson(Map<String, dynamic> json) => CapturedItem(
        kind: CapturedKind.values.firstWhere(
          (k) => k.name == json['kind'],
          orElse: () => CapturedKind.note,
        ),
        title: json['title'] as String? ?? '',
        details: json['details'] as String?,
        due: json['due'] as String?,
        person: json['person'] as String?,
        project: json['project'] as String?,
        tags: (json['tags'] as List<dynamic>?)?.whereType<String>().toList() ??
            const [],
        priority: CapturedPriority.values
            .where((p) => p.name == json['priority'])
            .firstOrNull,
        mood: json['mood'] as String?,
      );
}

/// Generic chat completion used by capture/translate.
/// OpenRouterClient implements it (including keyless local Ollama).
abstract interface class IntentLlm {
  Future<String> complete(String system, String user, {String? model});
}

String? _asOptionalString(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// Parse a (possibly sloppy) LLM reply into typed items. Exposed for tests.
List<CapturedItem> parseCaptureJson(String raw) {
  final start = raw.indexOf('{');
  final end = raw.lastIndexOf('}');
  if (start == -1 || end <= start) {
    throw const TranscriptionException(
      TranscriptionErrorCode.invalidResponse,
      'Capture LLM returned no JSON object',
    );
  }

  Object? parsed;
  try {
    parsed = jsonDecode(raw.substring(start, end + 1));
  } catch (_) {
    throw const TranscriptionException(
      TranscriptionErrorCode.invalidResponse,
      'Capture LLM returned unparseable JSON',
    );
  }

  final items = parsed is Map<String, dynamic> ? parsed['items'] : null;
  if (items is! List) {
    throw const TranscriptionException(
      TranscriptionErrorCode.invalidResponse,
      'Capture JSON missing items array',
    );
  }

  final result = <CapturedItem>[];
  for (final entry in items) {
    if (entry is! Map<String, dynamic>) continue;
    final title = _asOptionalString(entry['title']);
    if (title == null) continue; // items without a title are dropped

    final rawKind = _asOptionalString(entry['kind'])?.toLowerCase();
    final kind =
        CapturedKind.values.where((k) => k.name == rawKind).firstOrNull ??
            CapturedKind.note;

    final rawPriority = _asOptionalString(entry['priority'])?.toLowerCase();
    final priority = CapturedPriority.values
        .where((p) => p.name == rawPriority)
        .firstOrNull;

    final tags = entry['tags'];
    result.add(CapturedItem(
      kind: kind,
      title: title,
      details: _asOptionalString(entry['details']),
      due: _asOptionalString(entry['due']),
      person: _asOptionalString(entry['person']),
      project: _asOptionalString(entry['project']),
      tags: tags is List ? tags.whereType<String>().toList() : const [],
      priority: priority,
      mood: _asOptionalString(entry['mood']),
    ));
  }
  return result;
}

/// Extract structured intents from a cleaned transcript.
/// Empty text returns [] without calling the LLM.
Future<List<CapturedItem>> extractIntents(
  String text,
  IntentLlm llm, {
  String? model,
}) async {
  if (text.trim().isEmpty) return [];
  final reply = await llm.complete(captureSystemPrompt, text, model: model);
  return parseCaptureJson(reply);
}
