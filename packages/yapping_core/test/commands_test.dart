import 'package:test/test.dart';
import 'package:yapping_core/yapping_core.dart';

// Shared fixtures from spec/commands-contract.md — must match TS and Swift suites.

void main() {
  test('tambah tugas beli kopi -> add_task', () {
    expect(matchVoiceCommand('tambah tugas beli kopi'), const AddTaskCommand('beli kopi'));
  });

  test('add task buy coffee -> add_task', () {
    expect(matchVoiceCommand('add task buy coffee'), const AddTaskCommand('buy coffee'));
  });

  test('Tambah Tugas: beli kopi -> add_task (colon + case-insensitive)', () {
    expect(matchVoiceCommand('Tambah Tugas: beli kopi'), const AddTaskCommand('beli kopi'));
  });

  test('cari catatan flutter -> search', () {
    expect(matchVoiceCommand('cari catatan flutter'), const SearchCommand('flutter'));
  });

  test('search for flutter notes -> search', () {
    expect(matchVoiceCommand('search for flutter notes'), const SearchCommand('flutter notes'));
  });

  test('ringkas dokumen ini -> summarize', () {
    expect(matchVoiceCommand('ringkas dokumen ini'), const SummarizeCommand());
  });

  test('summarize this -> summarize', () {
    expect(matchVoiceCommand('summarize this'), const SummarizeCommand());
  });

  test('besok beli kopi -> null (normal dictation)', () {
    expect(matchVoiceCommand('besok beli kopi'), isNull);
  });

  test('tambah tugas (no title) -> null', () {
    expect(matchVoiceCommand('tambah tugas'), isNull);
  });

  test('empty/whitespace -> null', () {
    expect(matchVoiceCommand(''), isNull);
    expect(matchVoiceCommand('   '), isNull);
  });

  test('punctuation added by speech engines is ignored', () {
    expect(matchVoiceCommand('Search for pet tracker.'), const SearchCommand('pet tracker'));
    expect(matchVoiceCommand('Add task, buy coffee.'), const AddTaskCommand('buy coffee'));
    expect(matchVoiceCommand('Add a task. Buy coffee.'), const AddTaskCommand('Buy coffee'));
    expect(matchVoiceCommand('Ringkas.'), const SummarizeCommand());
    expect(matchVoiceCommand('Tambah tugas.'), isNull);
  });
}
