import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:keypress_simulator/keypress_simulator.dart';

/// Auto-paste: simulate Cmd+V (macOS) / Ctrl+V (Windows) so the transcription
/// lands in whatever app has focus — OpenWispher's CGEvent approach.
/// macOS requires the Accessibility permission (System Settings → Privacy).
class PasteService {
  static bool get isSupported =>
      !kIsWeb && (Platform.isMacOS || Platform.isWindows);

  /// True when we may synthesize key events. Windows needs no permission.
  Future<bool> isAccessAllowed() async {
    if (!isSupported) return false;
    if (Platform.isWindows) return true;
    try {
      return await KeyPressSimulator.instance.isAccessAllowed();
    } on Exception {
      return false;
    }
  }

  /// Opens the macOS Accessibility pane so the user can grant access.
  Future<void> requestAccess() async {
    if (!Platform.isMacOS) return;
    await KeyPressSimulator.instance.requestAccess();
  }

  /// Paste the current clipboard into the focused app.
  Future<void> pasteClipboard() async {
    if (!isSupported) return;
    // ModifierKey is deprecated in Flutter but keypress_simulator's API
    // still takes it; drop the ignore when the plugin migrates.
    // ignore: deprecated_member_use
    final modifier =
        // ignore: deprecated_member_use
        Platform.isMacOS ? ModifierKey.metaModifier : ModifierKey.controlModifier;
    await KeyPressSimulator.instance
        .simulateKeyDown(PhysicalKeyboardKey.keyV, [modifier]);
    await KeyPressSimulator.instance
        .simulateKeyUp(PhysicalKeyboardKey.keyV, [modifier]);
  }
}
