# Getting started

## Prerequisites

- macOS 14 or later to run Nesos; a Mac with a notch for the attached style
  (other Macs get the floating island).
- Xcode 26 or later to build it (Swift 6.2 tools, the macOS 26 SDK).

## Run from source

```sh
swift build && swift run Nesos
```

`swift build` also builds `libNesosMediaRemoteBridge.dylib`, the Now Playing
helper, next to the executable. The app's `Info.plist` is embedded in the
binary, so permission prompts work from `swift run` too. Strings are in English
there: translations are only compiled into the app bundle.

To work in Xcode, open `Package.swift`.

## Build the app

```sh
scripts/build-app.sh          # build/Nesos.app
scripts/build-app.sh --open   # and launch it
```

The script builds in release, assembles the bundle (helper library, icon,
translations) and signs it with the first "Apple Development" or "Developer
ID Application" identity in your keychain, or ad hoc when there is none. Set
`NESOS_SIGN_IDENTITY` to pick another. macOS ties permissions to the
signature: with an ad hoc one, it asks for them again after every build.

## Everyday commands

| Command | What it does |
|---|---|
| `swift build` | debug build |
| `swift test` | unit tests |
| `scripts/build-app.sh` | release app bundle |
| `scripts/make-dmg.sh` | disk image for a release, `build/Nesos-<version>.dmg`, signed with the release certificate if this Mac has it, ad hoc otherwise |
| `scripts/make-appcast.sh <notes>` | the signed update feed that goes with it, see [Releasing](releasing.md) |
| `scripts/release.sh <version> <notes>` | tests, builds, signs and publishes a version, see [Releasing](releasing.md) |
| `scripts/update-strings.sh` | adds new strings from the code to the string catalog |
| `scripts/make-icon.sh` | redraws the app icon and the one of the README from `NesosMark`, which the menu bar also uses |
| `scripts/make-dmg-background.sh` | redraws the background of the disk image |
| `scripts/render-trailer.sh <folder>` | films the companion for social networks: MP4, in English and French, tall and wide |
| `scripts/render-motion.sh` | renders the README animations from synthetic data into `docs/screenshots/*.webp` (needs Python with Pillow) |

## Debugging

Logs go to the unified log under the `app.nesos` subsystem:

```sh
log stream --predicate 'subsystem == "app.nesos"'
```

Four environment variables help with screenshots: `NESOS_EXPANDED=1` opens the
island at launch, `NESOS_PAGE=<feature id>` opens it on that feature's page.
`NESOS_WELCOME=<number>` opens the welcome window on that step, counted from 0.
`NESOS_SETTINGS=<general, profiles, shortcuts, appearance, pages, priority, permissions, about or a feature id>`
opens that page of Settings. `NESOS_LOCKED=1` shows the lock screen card without locking the Mac.

```sh
NESOS_EXPANDED=1 NESOS_PAGE=timer build/Nesos.app/Contents/MacOS/Nesos
```
