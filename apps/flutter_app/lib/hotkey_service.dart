import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hotkey_manager/hotkey_manager.dart';

/// System-wide hotkey that toggles recording (desktop only).
/// Same idea as OpenWispher's Carbon hotkey; hotkey_manager wraps the
/// platform APIs on macOS, Windows, and Linux.
class HotkeyService {
  static bool get isSupported =>
      !kIsWeb && (Platform.isMacOS || Platform.isWindows || Platform.isLinux);

  static HotKey defaultHotKey() => HotKey(
        key: PhysicalKeyboardKey.space,
        modifiers: [HotKeyModifier.alt],
        scope: HotKeyScope.system,
      );

  static HotKey fromJsonOrDefault(Map<String, dynamic>? json) {
    if (json == null) return defaultHotKey();
    try {
      return HotKey.fromJson(json);
    } catch (_) {
      return defaultHotKey();
    }
  }

  Future<void> register(HotKey hotKey, VoidCallback onPressed) async {
    if (!isSupported) return;
    try {
      await HotKeyManager.instance.unregisterAll();
      await HotKeyManager.instance.register(
        hotKey,
        keyDownHandler: (_) => onPressed(),
      );
    } on Exception {
      // Plugin unavailable (tests) — the in-app UI still works without it.
    }
  }

  Future<void> unregisterAll() async {
    if (!isSupported) return;
    try {
      await HotKeyManager.instance.unregisterAll();
    } on Exception {
      // See register().
    }
  }
}
