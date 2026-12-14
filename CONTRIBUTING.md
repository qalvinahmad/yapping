# Contributing to Yapping

Bug reports, fixes, docs, translations and new providers are all welcome. You do not need
to know all the languages in this repo: most changes touch one app.

By taking part you agree to the [code of conduct](CODE_OF_CONDUCT.md). Report security
problems [privately](SECURITY.md), not in an issue.

## Find something to do

| If you know | Start in |
|---|---|
| TypeScript, React | [`apps/web`](apps/web), [`packages/core`](packages/core) |
| Swift, SwiftUI | [`apps/apple`](apps/apple), [`packages/YappingCore`](packages/YappingCore) |
| Dart, Flutter | [`apps/flutter_app`](apps/flutter_app), [`packages/yapping_core`](packages/yapping_core) |
| React Native | [`apps/mobile`](apps/mobile) |
| Astro, CSS, WebGL | [`apps/landing`](apps/landing) |
| None of these | Docs, or try an app on your device and report what breaks |

[Open issues](https://github.com/qalvinahmad/yapping/issues) and the
[roadmap](docs/roadmap.md) list what is missing. Testing on real iOS, Android, Windows and
Linux devices helps most: see [what is not verified yet](docs/testing.md#what-is-covered).

For anything larger than a small fix, open an issue first so we can agree on the approach.

## Make a change

1. Fork the repo and create a branch from `main`.
2. Make the change, with a test if it changes behavior.
3. Run the checks below for the parts you touched.
4. Open a pull request. Say what changed, why, and how you tested it. Add a screenshot or
   recording for anything visible.

CI runs the same checks on every pull request.

## Behavior lives in the spec

Text clean-up, voice commands, dates, capture and provider rules are written down in
[`spec/`](spec/) and implemented three times. To change one of them:

1. Edit the contract in `spec/`, and `spec/prompts/` if a prompt changes.
2. Implement it in `packages/core` (TypeScript), `packages/yapping_core` (Dart) and
   `packages/YappingCore` (Swift).
3. Add the same test cases to all three test suites.
4. Update the apps only if the public API of a core changed.

Only know one of the three languages? Open the pull request with that one and say so.
Someone can help with the others before it is merged.

## Setup and checks

You need Node 22.23 or newer for the JavaScript parts.

```bash
# TypeScript core and web app
npm install
npm run build && npm test
npm run test:e2e                  # needs Chrome

# Landing page
npm run dev:landing               # http://localhost:4321
npm run test:site                 # builds the whole site; needs Chrome

# Dart core
cd packages/yapping_core && dart pub get && dart analyze && dart test

# Swift core
cd packages/YappingCore && swift build && swift test

# macOS and iOS app
brew install xcodegen
cd apps/apple && xcodegen generate
xcodebuild -project Yapping.xcodeproj -scheme Yapping-macOS build CODE_SIGN_IDENTITY="-"

# Flutter app
cd apps/flutter_app && flutter pub get && flutter analyze --no-fatal-infos && flutter test

# React Native app
npm run build -w @yapping/core
cd apps/mobile && npm install && npx tsc --noEmit
```

No API key is needed: `npm run mock-ai` starts a scripted AI server.
[How to use it](docs/testing.md#mock-ai-server).

## Style

- English for code, comments and commit messages.
- No emoji in the product UI. Use icons.
- Never commit a key, and never bundle one through `EXPO_PUBLIC_*` or `VITE_*`.
- Keep apps thin: logic that can live in a core should.
- Do not edit app icons by hand. Change `assets/icon/*.svg`, then run `npm run icons`.

## Add a speech-to-text provider

1. Add a row to the catalog in `spec/provider-contract.md`.
2. TypeScript: `packages/core/src/providers/<name>.ts`, implementing `SttProvider`. Export it.
3. Dart: `packages/yapping_core/lib/src/providers/<name>.dart`. Export it.
4. Swift: `packages/YappingCore/Sources/YappingCore/Providers/<Name>.swift`.
5. Register it in each app's settings.
6. Test the error rules (429, 5xx and timeouts fall back) in all three suites.

## Code from other projects

Yapping was informed by two apps, described in [`docs/`](docs/). Code from Muesli (MIT) may
be adapted if the pull request credits it. **Do not copy code from OpenWispher**: it has no
license.

Your contributions are released under the [MIT license](LICENSE).
