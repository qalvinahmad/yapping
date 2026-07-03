import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// API keys live in the OS secure store (Keychain on iOS/macOS, Keystore-backed
/// encrypted storage on Android, DPAPI on Windows) — never in plain
/// shared_preferences. Non-secret settings stay in SettingsStore.
class SecureKeyStore {
  static const _storage = FlutterSecureStorage();

  static const groq = 'yapping.key.groq';
  static const openai = 'yapping.key.openai';
  static const deepgram = 'yapping.key.deepgram';
  static const elevenlabs = 'yapping.key.elevenlabs';
  static const openrouter = 'yapping.key.openrouter';

  /// Missing platform support (tests, exotic Linux setups without a secret
  /// service) degrades to "no stored key" instead of crashing the app.
  Future<String> read(String key) async {
    try {
      return await _storage.read(key: key) ?? '';
    } on Exception {
      return '';
    }
  }

  Future<void> write(String key, String value) async {
    try {
      if (value.isEmpty) {
        await _storage.delete(key: key);
      } else {
        await _storage.write(key: key, value: value);
      }
    } on Exception {
      // Keep the in-memory value usable even when persistence fails.
    }
  }
}
