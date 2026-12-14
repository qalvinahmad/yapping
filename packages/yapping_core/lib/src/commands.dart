/// Voice Commands: deterministic (non-LLM) pattern matching over the raw
/// transcription, run before post-processing/Capture. Opt-in — see
/// spec/commands-contract.md for why raw text and why opt-in.
library;

sealed class VoiceCommand {
  const VoiceCommand();
}

class AddTaskCommand extends VoiceCommand {
  final String title;
  const AddTaskCommand(this.title);

  @override
  bool operator ==(Object other) => other is AddTaskCommand && other.title == title;
  @override
  int get hashCode => title.hashCode;
}

class SearchCommand extends VoiceCommand {
  final String query;
  const SearchCommand(this.query);

  @override
  bool operator ==(Object other) => other is SearchCommand && other.query == query;
  @override
  int get hashCode => query.hashCode;
}

class SummarizeCommand extends VoiceCommand {
  const SummarizeCommand();

  @override
  bool operator ==(Object other) => other is SummarizeCommand;
  @override
  int get hashCode => 0;
}

String? _trimmedGroup(RegExpMatch match, int index) {
  final value = match.group(index)?.trim();
  return (value != null && value.isNotEmpty) ? value : null;
}

/// Match an explicit voice command. Null means: treat as normal dictation.
VoiceCommand? matchVoiceCommand(String text) {
  // Speech engines punctuate ("Summarize."); that is not part of the command.
  final input = text.trim().replaceFirst(RegExp(r'[\s.,!?…。]+$'), '');
  if (input.isEmpty) return null;

  final addTask =
      RegExp(r'^(?:tambah|buat|bikin)\s+tugas\b[:,.\-]?\s*(.+)$', caseSensitive: false)
              .firstMatch(input) ??
          RegExp(r'^add\s+(?:a\s+)?task\b[:,.\-]?\s*(.+)$', caseSensitive: false)
              .firstMatch(input);
  if (addTask != null) {
    final title = _trimmedGroup(addTask, 1);
    if (title != null) return AddTaskCommand(title);
  }

  final search = RegExp(r'^(?:cari|carikan)(?:\s+catatan)?\b[:,.\-]?\s*(.+)$',
              caseSensitive: false)
          .firstMatch(input) ??
      RegExp(r'^search[:,.]?\s+(?:for\s+)?(.+)$', caseSensitive: false).firstMatch(input);
  if (search != null) {
    final query = _trimmedGroup(search, 1);
    if (query != null) return SearchCommand(query);
  }

  if (RegExp(r'^(?:ringkas|rangkum)(?:\s+.*)?$', caseSensitive: false).hasMatch(input) ||
      RegExp(r'^summarize(?:\s+.*)?$', caseSensitive: false).hasMatch(input)) {
    return const SummarizeCommand();
  }

  return null;
}
