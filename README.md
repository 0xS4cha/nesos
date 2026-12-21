# nesos

*νῆσος: island.*

A Dynamic Island for macOS. Nesos turns the MacBook notch (or the top of the screen on Macs without one) into a live area that expands to show what is happening right now.

## Features

- **Now Playing**: artwork, colours taken from the artwork, synced lyrics, seekable timeline, controls, audio output
- **Volume and brightness**: in the island, and optionally instead of the macOS indicator
- **Battery**: charging, fully charged, low battery
- **Bluetooth**: AirPods and other devices when they connect, with battery per earbud
- **Wi-Fi and VPN**: offline, network joined, VPN on or off
- **Downloads and AirDrop**: live progress, then "Show in Finder"
- **Shelf**: drag files onto the notch to park them, drag them out later, or AirDrop them
- **Calendar**: the next event shortly before it starts, with a Join button for video calls
- **Focus**: when a Focus turns on or off
- **Screen recording**: a red indicator with elapsed time
- **Timer**: set on a ruler in the island (drag it, or hold − / +), adjustable while it runs
- **Calls**: duration, microphone and camera in use, and a mute button that works in any app
- **Messages**: new messages from Messages, WhatsApp, Telegram, Slack… with a preview
- **Clipboard**: the last things you copied, to copy again in one click; passwords skipped
- **Favourites and playlists** for tracks playing in Music
- Trackpad haptics and optional sounds
- Attached to the notch or floating, opens on hover or click, every feature can be turned off

## Stack

- Swift 6 (strict concurrency, MainActor by default), SwiftUI and AppKit
- Swift Package, no Xcode project needed
- macOS 14 or later

## Run

```sh
swift build && swift run Nesos  # debug (swift build also builds the Now Playing helper)
swift test                      # unit tests
scripts/build-app.sh --open     # release build/Nesos.app
```

Open `Package.swift` in Xcode to work in the IDE.

## Docs

- [Architecture](docs/architecture.md)
- [Adding a feature](docs/adding-a-feature.md)

## Status

Early development.
