import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:yapping_core/yapping_core.dart';

import 'secure_keys.dart';

/// Provider choices shown in Settings. `local` runs whisper.cpp on-device via
/// FFI (all platforms); `localServer` targets an external OpenAI-compatible
/// server. See docs/local-ai.md.
enum ProviderChoice {
  local('Local (on-device Whisper)'),
  groq('Groq (Whisper)'),
  openai('OpenAI'),
  localServer('Local server (whisper.cpp)'),
  deepgram('Deepgram'),
  elevenlabs('ElevenLabs'),
  openrouter('OpenRouter (audio chat model)');

  final String label;
  const ProviderChoice(this.label);
}

/// On-device whisper.cpp model choices (ggml, downloaded on first use).
enum LocalModelChoice {
  tiny('Tiny (~75 MB, fastest)'),
  base('Base (~142 MB, balanced)'),
  small('Small (~466 MB, best quality)');

  final String label;
  const LocalModelChoice(this.label);
}

/// Target languages for Instant Translation. No "auto" — a translation needs
/// a specific target. Values are human-readable names, substituted directly
/// into the translate prompt.
enum TranslateLanguage {
  english('English'),
  indonesian('Indonesian'),
  japanese('Japanese'),
  korean('Korean'),
  chinese('Chinese'),
  spanish('Spanish'),
  french('French'),
  german('German');

  final String label;
  const TranslateLanguage(this.label);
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
  LocalModelChoice localModel;

  /// Desktop only: system-wide hotkey toggles recording.
  bool hotkeyEnabled;

  /// Desktop only: simulate Cmd+V / Ctrl+V into the focused app after copying.
  bool autoPaste;

  /// Capture Engine: extract tasks/ideas/notes into the AI Inbox.
  bool captureEnabled;

  /// Optional OpenAI-compatible chat endpoint for LLM steps (e.g. Ollama).
  /// Empty = OpenRouter.
  String llmBaseUrl;

  /// Memory Engine: embed captured items and auto-link related ones.
  bool memoryEnabled;

  /// Instant Translation: translate the cleaned result into [translateTargetLanguage].
  bool translateEnabled;
  TranslateLanguage translateTargetLanguage;

  /// Voice Commands: interpret phrases starting with tambah/cari/ringkas
  /// (or add/search/summarize) as commands instead of dictation. Opt-in —
  /// see spec/commands-contract.md for why this defaults to off.
  bool commandsEnabled;

  /// Serialized hotkey_manager HotKey (json), null = default Alt+Space.
  Map<String, dynamic>? hotkeyJson;

  AppSettings({
    this.provider = ProviderChoice.local,
    this.language = 'auto',
    this.groqApiKey = '',
    this.openaiApiKey = '',
    this.deepgramApiKey = '',
    this.elevenlabsApiKey = '',
    this.openrouterApiKey = '',
    this.localServerUrl = 'http://127.0.0.1:8080/v1',
    this.llmCleanup = false,
    this.localModel = LocalModelChoice.base,
    this.captureEnabled = false,
    this.llmBaseUrl = '',
    this.memoryEnabled = false,
    this.translateEnabled = false,
    this.translateTargetLanguage = TranslateLanguage.english,
    this.commandsEnabled = false,
    this.hotkeyEnabled = true,
    this.autoPaste = false,
    this.hotkeyJson,
  });
}

/// Non-secret settings + history on shared_preferences; API keys on the OS
/// secure store via [SecureKeyStore] (migrated from the v0.1 JSON on load).
class SettingsStore {
  static const _settingsKey = 'yapping.settings.v1';
  static const _historyKey = 'yapping.history.v1';

  final SharedPreferences _prefs;
  final SecureKeyStore _keys;

  SettingsStore(this._prefs, this._keys);

  static Future<SettingsStore> load() async =>
      SettingsStore(await SharedPreferences.getInstance(), SecureKeyStore());

  Future<AppSettings> readSettings() async {
    final raw = _prefs.getString(_settingsKey);
    Map<String, dynamic> json = {};
    if (raw != null) {
      try {
        json = jsonDecode(raw) as Map<String, dynamic>;
      } catch (_) {}
    }

    // One-time migration: v0.1 stored keys inside the settings JSON.
    final migrated = await _migrateLegacyKeys(json);
    if (migrated) {
      json = jsonDecode(_prefs.getString(_settingsKey) ?? '{}')
          as Map<String, dynamic>;
    }

    return AppSettings(
      provider: ProviderChoice.values.firstWhere(
        (p) => p.name == json['provider'],
        orElse: () => ProviderChoice.local,
      ),
      language: json['language'] as String? ?? 'auto',
      groqApiKey: await _keys.read(SecureKeyStore.groq),
      openaiApiKey: await _keys.read(SecureKeyStore.openai),
      deepgramApiKey: await _keys.read(SecureKeyStore.deepgram),
      elevenlabsApiKey: await _keys.read(SecureKeyStore.elevenlabs),
      openrouterApiKey: await _keys.read(SecureKeyStore.openrouter),
      localServerUrl:
          json['localServerUrl'] as String? ?? 'http://127.0.0.1:8080/v1',
      llmCleanup: json['llmCleanup'] as bool? ?? false,
      localModel: LocalModelChoice.values.firstWhere(
        (m) => m.name == json['localModel'],
        orElse: () => LocalModelChoice.base,
      ),
      captureEnabled: json['captureEnabled'] as bool? ?? false,
      llmBaseUrl: json['llmBaseUrl'] as String? ?? '',
      memoryEnabled: json['memoryEnabled'] as bool? ?? false,
      translateEnabled: json['translateEnabled'] as bool? ?? false,
      translateTargetLanguage: TranslateLanguage.values.firstWhere(
        (l) => l.name == json['translateTargetLanguage'],
        orElse: () => TranslateLanguage.english,
      ),
      commandsEnabled: json['commandsEnabled'] as bool? ?? false,
      hotkeyEnabled: json['hotkeyEnabled'] as bool? ?? true,
      autoPaste: json['autoPaste'] as bool? ?? false,
      hotkeyJson: json['hotkey'] as Map<String, dynamic>?,
    );
  }

  Future<bool> _migrateLegacyKeys(Map<String, dynamic> json) async {
    const legacyFields = {
      'groqApiKey': SecureKeyStore.groq,
      'openaiApiKey': SecureKeyStore.openai,
      'deepgramApiKey': SecureKeyStore.deepgram,
      'elevenlabsApiKey': SecureKeyStore.elevenlabs,
      'openrouterApiKey': SecureKeyStore.openrouter,
    };
    var found = false;
    for (final entry in legacyFields.entries) {
      final value = json[entry.key] as String?;
      if (value != null && value.isNotEmpty) {
        await _keys.write(entry.value, value);
        found = true;
      }
      json.remove(entry.key);
    }
    if (found) {
      await _prefs.setString(_settingsKey, jsonEncode(json));
    }
    return found;
  }

  Future<void> writeSettings(AppSettings settings) async {
    await _keys.write(SecureKeyStore.groq, settings.groqApiKey);
    await _keys.write(SecureKeyStore.openai, settings.openaiApiKey);
    await _keys.write(SecureKeyStore.deepgram, settings.deepgramApiKey);
    await _keys.write(SecureKeyStore.elevenlabs, settings.elevenlabsApiKey);
    await _keys.write(SecureKeyStore.openrouter, settings.openrouterApiKey);
    await _prefs.setString(
      _settingsKey,
      jsonEncode({
        'provider': settings.provider.name,
        'language': settings.language,
        'localServerUrl': settings.localServerUrl,
        'llmCleanup': settings.llmCleanup,
        'localModel': settings.localModel.name,
        'captureEnabled': settings.captureEnabled,
        'llmBaseUrl': settings.llmBaseUrl,
        'memoryEnabled': settings.memoryEnabled,
        'translateEnabled': settings.translateEnabled,
        'translateTargetLanguage': settings.translateTargetLanguage.name,
        'commandsEnabled': settings.commandsEnabled,
        'hotkeyEnabled': settings.hotkeyEnabled,
        'autoPaste': settings.autoPaste,
        if (settings.hotkeyJson != null) 'hotkey': settings.hotkeyJson,
      }),
    );
  }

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
