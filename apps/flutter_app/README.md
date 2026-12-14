# Yapping for Windows and Linux (Flutter)

The desktop app, built on the Dart core [`yapping_core`](../../packages/yapping_core). It
also runs on macOS, Android and iOS.

```bash
flutter pub get
flutter run -d windows     # or linux, macos, android
flutter test
```

- **Alt+Space** starts and stops dictation from any app. Change it in Settings.
- Auto-paste types the result into the focused app. On macOS it needs the Accessibility
  permission.
- Local speech-to-text uses whisper.cpp (`lib/local_whisper.dart`); the model downloads on
  first use.

| File | Role |
|---|---|
| `lib/home_page.dart` | Main screen and dictation flow |
| `lib/transcriber.dart` | Providers and the transcribe → clean → capture pipeline |
| `lib/memory_store.dart` | SQLite inbox and links |
| `lib/hotkey_service.dart`, `lib/paste_service.dart` | Global shortcut and auto-paste |
| `lib/secure_keys.dart` | API keys in the system keychain |
