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
| `Shared/AudioRecorderService.swift` | AVAudioRecorder, WAV 16 kHz mono |
| `Shared/KeychainStore.swift` | API keys in the Keychain |
| `Shared/SettingsStore.swift` | Non-secret settings + history in UserDefaults |
| `Shared/ContentView.swift`, `SettingsView.swift` | SwiftUI UI (platform-conditional) |
| `project.yml` | XcodeGen definition — targets, entitlements, Info.plist |

## Notes

- macOS sandbox is **off** (direct distribution) so future auto-paste/global-hotkey
  can post events — same trade-off as Muesli/OpenWispher.
- Local AI on macOS: pick the **Local server** provider and run
  `whisper-server -m ggml-base.bin --port 8080`. On-device WhisperKit is the
  roadmap adapter (see `docs/platform-guide.md`).
- For deeper macOS integration patterns (notch overlay, meeting capture,
  CoreML ASR), study the reference repos: `muesli-main/` (MIT) and
  `openwispher-main/` (no license — ideas only, never copy code).
