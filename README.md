# OpenCode iOS Client

SwiftUI iOS client for connecting to an OpenCode server from iPhone or iPad.

## Features

- Connect to an OpenCode server with Basic Auth credentials.
- Browse sessions, create new sessions, and continue chat conversations.
- Stream assistant responses through Server-Sent Events.
- Select providers, models, agents, and projects.
- Browse project files and open a terminal connection when the server supports it.
- Store server connection settings locally on device.

## Reference Implementation

This iOS client mirrors the behavior of the OpenCode Desktop client. When adding features or fixing bugs that involve the server API, SSE event handling, session/message models, or the prompt flow, consult the Desktop source as the source of truth:

- Upstream OpenCode repository: https://github.com/sst/opencode
- Desktop app source: `packages/app/src/` (SolidJS renderer, event handling in `context/server-session.ts`, prompt submission in `components/prompt-input/submit.ts`)
- Generated SDK client: `packages/sdk/js/src/v2/` (endpoint definitions and response types)
- Server protocol definitions: `packages/protocol/src/` and `packages/schema/src/`

The iOS client uses the same v1 instance HTTP routes as Desktop (`/session/:id/prompt_async`, `/session/:id/message`, `/global/event`, `/agent`, `/project`, `/global/health`), not the v2 `/api/*` routes. SSE event types and `message.part.*` handling follow the Desktop `server-session.ts` event reducer.

## Requirements

- macOS with Xcode installed.
- iOS 17.0+ deployment target.
- Swift 5.10.
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) for generating the Xcode project.

## Quick Start

Start the OpenCode server on the computer that runs your OpenCode workspace first.

macOS or Linux:

```sh
OPENCODE_SERVER_PASSWORD=SET_PASSWORD opencode serve --port 4096 --hostname 0.0.0.0
```

Windows PowerShell:

```powershell
$env:OPENCODE_SERVER_PASSWORD="SET_PASSWORD"
opencode serve --port 4096 --hostname 0.0.0.0
```

Windows Command Prompt:

```bat
set OPENCODE_SERVER_PASSWORD=SET_PASSWORD
opencode serve --port 4096 --hostname 0.0.0.0
```

Replace `SET_PASSWORD` with your own local password. Do not commit real passwords to this repository.

`opencode serve` runs the headless HTTP server used by this iOS client. The default server hostname is `127.0.0.1`, so `--hostname 0.0.0.0` is needed when connecting from another device on your local network. Make sure your firewall allows inbound traffic on port `4096`.

Then generate and open the iOS project:

```sh
./setup.sh
open OpenCode.xcodeproj
```

`setup.sh` installs XcodeGen with Homebrew if it is missing, then generates `OpenCode.xcodeproj` from `project.yml`.

In the app, enter:

- Server URL: `http://YOUR_COMPUTER_LAN_IP:4096`
- Username: `opencode`
- Password: the value you used for `OPENCODE_SERVER_PASSWORD`

For local network testing, use your computer's LAN IP address instead of `localhost`, because the iOS simulator and physical devices do not resolve `localhost` to the computer running OpenCode.

## Project Structure

```text
OpenCode/
  Models/        App and API data models
  Services/      HTTP, SSE, WebSocket, and Keychain services
  ViewModels/    SwiftUI observable view models
  Views/         SwiftUI screens and shared components
  Resources/     Info.plist, launch screen storyboard, and app icon assets
project.yml      XcodeGen project definition
setup.sh         Project bootstrap script
```

## Asset Attribution

The iOS app icon assets under `OpenCode/Resources/AppIcons/` were copied from the OpenCode project assets at `packages/desktop/icons/{prod,dev,beta}/ios` in the upstream repository.

The upstream OpenCode repository includes an MIT license copyright notice for `opencode`. Keep the upstream license notice with redistributed copies of these assets, and re-check the upstream repository license before publishing if the source asset licensing changes.

## Privacy and Public Repository Notes

This repository intentionally excludes local Xcode state, build artifacts, signing assets, exported runtime data, and local secret/config files through `.gitignore`.

Do not commit:

- Apple signing certificates, provisioning profiles, or developer profiles.
- Local `xcuserdata` or `*.xcuserstate` files.
- Real server URLs, usernames, passwords, API tokens, or exported UserDefaults/Keychain data.
- Environment files or local `.xcconfig` files containing secrets.

The app stores server credentials on the device at runtime. Those values are not part of the source tree and should never be exported into the repository.

## Development Notes

- The generated `OpenCode.xcodeproj` is ignored. Regenerate it with `./setup.sh` after changing `project.yml`.
- `OpenCode/Resources/LaunchScreen.storyboard` is required for full-screen display on modern iPhones.
- Keep `UILaunchStoryboardName: LaunchScreen` in `project.yml` under `info.properties`; verify the built app bundle's `Info.plist` if launch screen behavior changes.
