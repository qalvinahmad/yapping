# Contributing to Yapping

Thanks for helping! Yapping is a monorepo with one behavioral spec and two core
implementations — the workflow below keeps them from drifting.

## The golden rule

Behavior changes go: **`spec/` → both cores → apps.**

1. Edit `spec/provider-contract.md` (and `spec/prompts/*` if prompts change).
2. Implement in `packages/core` (TypeScript) **and** `packages/yapping_core` (Dart).
3. Add/adjust the shared test fixtures in **both** test suites.
4. Update apps only if the public core API changed.

PRs that change one core without the other will be asked to add the twin.

## Setup & verification

```bash
# TypeScript core + web
npm install
npm run build -w @yapping/core && npm test -w @yapping/core
npm run build -w yapping-web

# Dart core
cd packages/yapping_core && dart pub get && dart analyze && dart test

# Flutter app
cd apps/flutter_app && flutter pub get && flutter analyze && flutter test

# React Native app
cd apps/mobile && npm install && npx tsc --noEmit
```

CI (`.github/workflows/ci.yml`) runs the same commands on every PR.

## Code style

- English for code, identifiers, comments, and commit messages.
- No emoji in product UI — use icon assets/SVGs.
- Keys/secrets: BYOK only. Never commit a key, never add a bundled key,
  never introduce `EXPO_PUBLIC_*` / `VITE_*` secrets.
- Keep the platform layer thin: anything that could live in a core, should.

## Adding a new STT provider

1. Add a row to the catalog in `spec/provider-contract.md`.
2. TS: `packages/core/src/providers/<name>.ts` implementing `SttProvider`; export it.
3. Dart: `packages/yapping_core/lib/src/providers/<name>.dart`; export it.
4. Register it in each app's provider registry (settings dropdown).
5. Add error-policy tests (429/5xx/timeout → fallback) in both suites.

## Reference repos

`muesli-main/` (MIT) and `openwispher-main/` (no license) are study material, excluded
from git. **Do not copy code from OpenWispher** — it has no license. Muesli code may be
adapted with attribution in the PR description.

## Reporting issues

Include: platform (Android/iOS/Web/Windows/macOS), app (`flutter_app`/`mobile`/`web`),
provider + model, and whether local or cloud mode was active.
