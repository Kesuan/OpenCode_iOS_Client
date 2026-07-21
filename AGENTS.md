# AGENTS.md

Instructions for coding agents working in this repository.

## Project

This is the standalone iOS client for OpenCode.

- Source lives under `OpenCode/`.
- The Xcode project is generated from `project.yml` with XcodeGen.
- Run `./setup.sh` to regenerate `OpenCode.xcodeproj`.
- The deployment target is iOS 17.0.
- Use SwiftUI and the Observation framework patterns already present in the app.

## Style

- Keep changes small and close to the existing structure.
- Prefer one clear function unless a helper names a real concept or removes meaningful complexity.
- Prefer `const`-style Swift declarations with `let` where values do not change.
- Avoid broad abstractions for single-use code.
- Avoid committing generated or local user files.

## Privacy

This repository is intended to be public.

- Never commit real server credentials, tokens, passwords, local network details, exported UserDefaults, or Keychain dumps.
- Never commit Apple signing certificates, provisioning profiles, `.developerprofile` files, or private keys.
- Do not commit `xcuserdata`, `*.xcuserstate`, DerivedData, archives, `.ipa` files, or local `.xcconfig` secret files.
- Keep placeholder examples generic.

## iOS Requirements

- Never remove or modify `OpenCode/Resources/LaunchScreen.storyboard` unless the replacement is verified on modern iPhones.
- `UILaunchStoryboardName` must be generated from `project.yml` via `info.properties.UILaunchStoryboardName: LaunchScreen`.
- Do not rely only on `INFOPLIST_KEY_UILaunchStoryboardName`; verify the built app bundle contains `UILaunchStoryboardName` after launch screen or plist changes.

## Verification

- After project configuration changes, run `./setup.sh`.
- Prefer building with Xcode or `xcodebuild` from this repository root.
- If launch screen or plist generation changes, inspect the built `OpenCode.app/Info.plist`, not only Xcode build settings.

## Reference Implementation

This iOS client follows the OpenCode Desktop client as its reference implementation. The Desktop source is the source of truth for server API contracts, SSE event handling, session/message models, and the prompt flow.

- Upstream repository: https://github.com/sst/opencode
- Key Desktop sources to consult:
  - `packages/app/src/context/server-session.ts` — SSE event reducer (`message.part.delta`, `message.part.updated`, `message.removed`, `session.status`, etc.)
  - `packages/app/src/components/prompt-input/submit.ts` — prompt submission via `client.session.promptAsync`
  - `packages/sdk/js/src/v2/gen/sdk.gen.ts` — generated SDK endpoint definitions
  - `packages/protocol/src/` and `packages/schema/src/` — server protocol and schema definitions

The iOS client uses the same v1 instance HTTP routes as Desktop (`/session/:id/prompt_async`, `/session/:id/message`, `/session/:id/abort`, `/global/event`, `/agent`, `/project`, `/global/health`), not the v2 `/api/*` routes. When changing SSE event handling, message decoding, or prompt behavior, align with the Desktop implementation to keep behavior consistent across clients.
