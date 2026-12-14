# Yapping for iOS & macOS (Swift)

Native SwiftUI app — one codebase, two targets — built on the
[`YappingCore`](../../packages/YappingCore) Swift package.

## Build

```bash
brew install xcodegen        # once
cd apps/apple
xcodegen generate            # creates Yapping.xcodeproj (gitignored)
open Yapping.xcodeproj
```

Pick the **Yapping-macOS** or **Yapping-iOS** scheme and run. CLI builds:

```bash
xcodebuild -project Yapping.xcodeproj -scheme Yapping-macOS build CODE_SIGN_IDENTITY="-"
xcodebuild -project Yapping.xcodeproj -scheme Yapping-iOS \
  -destination "generic/platform=iOS Simulator" build CODE_SIGNING_ALLOWED=NO
```

(The iOS scheme needs the iOS simulator runtime installed:
Xcode → Settings → Components.)

## What's inside

| File | Role |
|---|---|
| `Shared/AppModel.swift` | State + record→transcribe→post-process pipeline (all logic calls YappingCore) |
| `Shared/StatusPill.swift` | Floating status pill (macOS) |
| `Shared/Microphone.swift` | Recorder protocol, plus a WAV-file stand-in for Debug builds |
| `YappingPlatform` (package) | Recorder, Apple Speech, global hotkey, auto-paste |
| `Shared/KeychainStore.swift` | API keys in the Keychain |
| `Shared/SettingsStore.swift` | Non-secret settings + history in UserDefaults |
| `Shared/ContentView.swift`, `SettingsView.swift` | SwiftUI UI (platform-conditional) |
| `project.yml` | XcodeGen definition — targets, entitlements, Info.plist |

## Using it on macOS

- **⌥Space** in any app: tap to start and stop, or hold to talk. **Esc** cancels.
- The **status pill** appears at the bottom center of the screen your pointer is on, also
  over full-screen apps. ✕ cancels, the red button finishes.
- The text is copied, and typed into the focused app if you allow Accessibility.
- Settings let you change the shortcut, hide the pill, or turn off typing.

## Troubleshooting

**The pill does not appear**

1. Yapping must be running. Its window can be closed, but the app cannot be quit.
2. Check that **Show the floating status pill** is on in Settings.
3. Another app may use ⌥Space too. macOS does not report this: both apps may react, or only
   one. Pick ⌃⌥Space or ⇧⌥Space in Settings.

**It says the microphone is denied**: allow Yapping in System Settings → Privacy &
Security → Microphone.

**Text is copied but not typed**: allow Yapping under Privacy & Security → Accessibility.
Local builds are signed ad hoc, so macOS may ask again after each rebuild.

## Notes

- The macOS sandbox is **off** (direct distribution), because auto-paste posts key events
  into other apps.
- **Apple Speech** is the default provider. It runs on-device when the language model is
  installed (macOS/iOS 26+); otherwise the audio goes to Apple.
- For a local server, pick **Local server** and run
  `whisper-server -m ggml-base.bin --port 8080`.
- Testing without speaking: see [docs/testing.md](../../docs/testing.md).
