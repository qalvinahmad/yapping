import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:yapping_core/yapping_core.dart';

/// Provider choices shown in Settings. `localServer` is the portable local-AI
/// path on desktop (whisper.cpp / faster-whisper); see docs/local-ai.md.
enum ProviderChoice {
  groq('Groq (Whisper)'),
  openai('OpenAI'),
  localServer('Local server (whisper.cpp)'),
  deepgram('Deepgram'),
  elevenlabs('ElevenLabs'),
  openrouter('OpenRouter (audio chat model)');

  final String label;
  const ProviderChoice(this.label);
}

class AppSettings {
  ProviderChoice provider;
  String language;
  String groqApiKey;
  String openaiApiKey;
  String deepgramApiKey;
  String elevenlabsApiKey;
  String openrouterApiKey;
  String localServerUrl;
  bool llmCleanup;

  AppSettings({
    this.provider = ProviderChoice.groq,
    this.language = 'auto',
    this.groqApiKey = '',
    this.openaiApiKey = '',
    this.deepgramApiKey = '',
    this.elevenlabsApiKey = '',
    this.openrouterApiKey = '',
    this.localServerUrl = 'http://127.0.0.1:8080/v1',
    this.llmCleanup = false,
  });
}

/// Settings + history persistence on shared_preferences.
/// BYOK: keys stay on this device only. TODO(v0.2): flutter_secure_storage.
class SettingsStore {
  static const _settingsKey = 'yapping.settings.v1';
  static const _historyKey = 'yapping.history.v1';

  final SharedPreferences _prefs;

  SettingsStore(this._prefs);

  static Future<SettingsStore> load() async =>
      SettingsStore(await SharedPreferences.getInstance());

  AppSettings readSettings() {
    final raw = _prefs.getString(_settingsKey);
    if (raw == null) return AppSettings();
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return AppSettings(
        provider: ProviderChoice.values.firstWhere(
          (p) => p.name == json['provider'],
          orElse: () => ProviderChoice.groq,
        ),
        language: json['language'] as String? ?? 'auto',
        groqApiKey: json['groqApiKey'] as String? ?? '',
        openaiApiKey: json['openaiApiKey'] as String? ?? '',
        deepgramApiKey: json['deepgramApiKey'] as String? ?? '',
        elevenlabsApiKey: json['elevenlabsApiKey'] as String? ?? '',
        openrouterApiKey: json['openrouterApiKey'] as String? ?? '',
        localServerUrl:
            json['localServerUrl'] as String? ?? 'http://127.0.0.1:8080/v1',
        llmCleanup: json['llmCleanup'] as bool? ?? false,
      );
    } catch (_) {
      return AppSettings();
    }
  }

  Future<void> writeSettings(AppSettings settings) => _prefs.setString(
        _settingsKey,
        jsonEncode({
          'provider': settings.provider.name,
          'language': settings.language,
          'groqApiKey': settings.groqApiKey,
          'openaiApiKey': settings.openaiApiKey,
          'deepgramApiKey': settings.deepgramApiKey,
          'elevenlabsApiKey': settings.elevenlabsApiKey,
          'openrouterApiKey': settings.openrouterApiKey,
          'localServerUrl': settings.localServerUrl,
          'llmCleanup': settings.llmCleanup,
        }),
      );

  List<HistoryEntry> readHistory() {
    final raw = _prefs.getString(_historyKey);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .map((e) => HistoryEntry.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> writeHistory(List<HistoryEntry> history) => _prefs.setString(
        _historyKey,
        jsonEncode(history.take(100).map((e) => e.toJson()).toList()),
      );

  Future<void> clearHistory() async {
    await _prefs.remove(_historyKey);
  }
}
