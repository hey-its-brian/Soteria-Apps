# Soteria for Mac

A menu bar app that watches a [Soteria](https://github.com/hey-its-brian/soteria) server. It only reads: it cannot start, change or delete backups.

![The panel when all is well, with a failure, with an overdue backup, and without a connection](docs/panels.png)

## The icon

![The five icons on a light and a dark menu bar](docs/icons.png)

| Icon | Meaning |
| --- | --- |
| S | All clear |
| Arrow | A backup is running |
| ! | Something needs attention, such as a system that is not set up yet |
| Red ! | A backup failed or is overdue, or there is a problem with the backup disk |
| Faded slash | No answer from the server |

Click it for the state of each system, the next backup and the free disk space. **OPEN SOTERIA** opens the web page.

You get a notification when a backup fails, a system becomes overdue, or the backup disk has a problem. Each problem is announced once. Not reaching the server only changes the icon, so a laptop away from home stays quiet.

## Install

Needs macOS 14 or newer, Xcode, and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```
./scripts/build.sh --install
```

Click the icon, then type your server's address (`tower` means `http://tower:8484`) and your Soteria password. macOS asks whether Soteria may use the local network and send notifications. Allow both. If the icon stays faded, turn Soteria on in System Settings > Privacy & Security > Local Network.

To build with another Apple developer account, change `DEVELOPMENT_TEAM` in `project.yml`.

## How it works

- It signs in with the web password and reads `/api/overview` every minute, or more often while a backup runs or the panel is open.
- The password is kept in the Keychain and sent only to the address you typed. Redirects are not followed.
- After a refused password it stops trying until you press the refresh button or save the settings. Soteria locks out an address after five wrong passwords.
- Soteria uses plain HTTP, so use this on your own network, over a VPN, or with an HTTPS reverse proxy.

## Development

`xcodegen generate` makes the Xcode project. Debug builds use their own settings and Keychain entry, apart from the installed app. To point one at a test copy of Soteria, set `SOTERIA_URL` and `SOTERIA_PASSWORD` in its environment.

```
xcodegen generate
xcodebuild -project Soteria.xcodeproj -scheme Soteria -destination "platform=macOS" test
```

Two tests are skipped unless you set a variable: `TEST_RUNNER_SOTERIA_URL` with `TEST_RUNNER_SOTERIA_PASSWORD` runs against a real server, and `TEST_RUNNER_PICTURES=/some/folder` draws the pictures above. `Icon/render.swift` draws the app icon.

Fonts: Orbitron and Share Tech Mono, both under the SIL Open Font License.
