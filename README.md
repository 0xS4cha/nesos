<p align="center"><img src="docs/screenshots/icon.png" width="128" alt="Nesos icon"></p>

<h1 align="center">Nesos</h1>

<p align="center"><em>νῆσος: island.</em> A free, open source Dynamic Island for your Mac's notch.</p>

<p align="center"><a href="https://nesos.sacha-dev.me">Website</a> · <a href="https://nesos.sacha-dev.me/download/">Download</a> · <a href="https://nesos.sacha-dev.me/widgets/">Widgets</a></p>

<p align="center">
  <img src="docs/screenshots/hero.webp" width="760" alt="The island opens on the player when the pointer reaches the notch, closes, shows the volume, then the companion drops out from under it">
  <br>
  <img src="docs/screenshots/activities.webp" width="760" alt="A timer in its ring, a message on a line under the notch, an export that fills its ring, then a call that gets muted, with the timer waiting in a bubble">
  <br>
  <img src="docs/screenshots/lock.webp" width="760" alt="The lock screen: a glass card with a timer, and a click on the artwork beside it brings the player forward">
</p>

Nesos turns the MacBook notch into a live area for what is happening right now:
the track playing, a call, a new message, a timer, a download. Hover it for a
peek, stay and it opens; swipe it and the activity steps aside. On Macs without a notch it floats
under the menu bar.

## Features

| Area | Features |
|---|---|
| Media | Now Playing with synced lyrics, favourites and playlists in Music |
| System | volume, brightness (instead of the macOS indicator), volume per app, battery, Bluetooth, Wi-Fi and VPN, drives, Focus, screen recording, CPU, memory and network stats, microphone and camera in use, lock screen card |
| Files | downloads and AirDrop, a shelf for dropped files, screenshots, clipboard history |
| Communication | calls with a mute button, messages from Messages, WhatsApp, Slack…, a teleprompter and a mirror under the camera |
| Time | calendar with Join, timer |
| Tools | stay awake, colour picker, cleaning mode, [Claude Code](docs/claude-code.md) and [Codex](docs/codex.md) sessions, [your own scripts](docs/local-api.md), [widgets](docs/widgets.md), GitHub Actions builds |
| Updates | new versions installed in one click |

Details, settings and permissions: [docs/features.md](docs/features.md).

- **Fits your notch**: attached and sized to it, or floating; stays put across Spaces and full-screen apps.
- **Follows macOS**: widget style (default, dark, clear, tinted), glass or minimal black, trackpad haptics.
- **Alive**: the artwork grows into the player, a second activity comes off like a drop, and the island gives way under your fingers.
- **A companion, if you like**: a little blob that lives in the notch and reacts to your music, timers, builds and coding agents.
- **Yours to arrange**: starts with the essentials, the rest is a switch away; a page of blocks to place, and you choose what wins the notch.
- **Fits the moment**: profiles that follow your Focus, and shortcuts to run the island from the keyboard.
- **Private**: everything stays on the Mac; only lyrics lookups and requests to GitHub leave it, and they can be turned off.
- **Six languages**: English, French, German, Italian, Portuguese (Brazil) and Spanish.

## Install

Download the `.dmg` from the [latest release](https://github.com/0xS4cha/nesos/releases/latest), open it and drag Nesos to Applications.
Or with [Homebrew](https://brew.sh): `brew install --cask 0xs4cha/nesos/nesos`.

It needs macOS 14 or later, on Apple silicon or Intel (Intel support is in beta).
Launch it from Applications: from Downloads, macOS does not keep its permissions.
The build is not notarized yet, so macOS blocks the first launch: open
**System Settings › Privacy & Security** and click **Open Anyway** next to Nesos.

## Build from source

```sh
swift build && swift run Nesos   # run from source
swift test                       # tests
scripts/build-app.sh --open      # build and open build/Nesos.app
```

Requires Xcode 26 or later. See [Getting started](docs/getting-started.md).

## Documentation

- [Getting started](docs/getting-started.md)
- [Features](docs/features.md)
- [Claude Code in the island](docs/claude-code.md)
- [Codex in the island](docs/codex.md)
- [Local API and the `nesos` command](docs/local-api.md)
- [Script widgets](docs/widgets.md)
- [Architecture](docs/architecture.md)
- [Adding a feature](docs/adding-a-feature.md)

## Built with

Swift 6, SwiftUI and AppKit, as a Swift package with one module per feature.
Now Playing reads MediaRemote through a small helper library loaded by
`/usr/bin/perl`, the approach that still works since macOS 15.4.

## Contributing

Issues and pull requests are welcome: see [CONTRIBUTING](CONTRIBUTING.md) and the
[code of conduct](CODE_OF_CONDUCT.md). Report security issues privately, as
described in [SECURITY](SECURITY.md).

## License

[GPL-3.0](LICENSE). Nesos is not affiliated with Apple.
