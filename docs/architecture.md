# Architecture

Nesos is a Swift package split into small modules. Dependencies only point down.

```
NesosApp            composition root: builds the graph, lists the features
 ├── NesosUI        panel, notch geometry, island rendering, drop zone, settings window
 ├── Feature*       one module per feature, see the table below
 │    └── NesosSystem   bridges shared by features: audio volume, display brightness, running tools, the Focus, global shortcuts
 └── NesosKit       models, IslandFeature protocol, IslandController, FeatureHost,
                    Setting, DropTarget, shared components (LevelGauge, LevelRing, AirDrop)

MediaRemoteBridge   Objective-C dylib, never linked: loaded by /usr/bin/perl
```

Features depend on `NesosKit` and `NesosSystem` only, except Updates, which
uses the one third-party package, Sparkle. They never see the
window, the island's AppKit plumbing or other features.

## Data flow

```
Feature ──present/dismiss──▶ IslandContext ──▶ IslandController (@Observable)
                                                    │
                       IslandWindowController ──────┤ hover
                                                    ▼
                                              IslandRootView
```

1. `FeatureHost` starts each feature's `run(in:)` in its own task.
2. A feature presents `IslandActivity` values through its `IslandContext`.
   The context stamps them with the feature's id, so keys never collide.
3. `IslandController` keeps every live activity and ranks them: critical
   alerts first, then the feature order chosen in Settings › Priority, then
   `ActivityPriority`, then the most recent. The first is `current`, the second
   `secondary` (shown in a bubble beside the closed island). Activities swiped
   away are `hidden` until a swipe down. Transient activities expire on their own.
4. `IslandRootView` renders `idle`, `compact`, `peek` or `expanded` from the controller.
   `SlotLayout` measures both sides of the closed island and gives them the same width; the controller keeps
   it, since the window needs it to know where clicks go. An activity that announces itself is in `peek` for a while.
   `IslandBody` draws the black shape around it and follows `IslandPull`, so that
   fingers on the trackpad never redraw the content. `HeroFlight` carries what is
   marked in both views from one to the other, above the island.
5. `IslandWindowController` tracks the pointer, lets clicks through outside the
   island and tells the controller when the island is hovered.

## Conventions

- Swift 6 language mode, every module `@MainActor` by default. Code that runs
  off the main actor (IOKit callbacks, `Shape`) is marked `nonisolated`.
- Concurrency is structured: a feature's life is a task, stopping it is
  cancellation. No Combine; `DispatchQueue` only where a C API asks for one.
- State uses `@Observable`. Views stay dumb: they read state, they do not own it.
- Sizes and radii live in `IslandLayout` only, so the drawing and the
  hit-testing cannot drift apart.
- Tests use Swift Testing (`swift test`).

## Look and feel

- **Styles**: attached to the notch, or a floating capsule (automatic on
  screens without a notch). `NotchGeometry` resolves the style;
  `IslandLayout` holds every size, for both drawing and hit-testing.
- **Accent**: each activity can carry a colour; the Classic look outlines the
  island with it.
- **Expanded pages**: the live activity first, then the home widget of each
  running feature. Dots below them; a two-finger swipe changes page.
- **Gestures**: a vertical two-finger swipe hides or brings back activities,
  and closes or opens the island (`IslandWindowController.handleSwipe`).
- **Feedback**: `Feedback` plays trackpad haptics and optional sounds.
- **Motion**: springs in `IslandAnimation`; content swaps blur and scale.
- **Scale**: `IslandStyle.swift` holds the whites of the island, `.ink(…)` for text and
  `.surface(…)` for what is behind it, and its radii, `Corner`. The whites get stronger with
  Increase Contrast, so use them instead of `.white.opacity(…)`.
- **Pictures**: `NESOS_SHOWCASE=<folder> swift test --filter ShowcaseTests` draws the real views,
  and a widget while it refreshes, to compare two versions.

## Settings

The settings window (menu bar icon › Settings…, or open Nesos again when the
icon is hidden) has six tabs: General, Appearance, Features, Priority,
Permissions and About.

- **Features** has one section per feature, built from `FeatureHost.features`,
  with an on/off switch and the view from `makeSettingsView()`.
- **Permissions** lists the `Permission`s that enabled features declare, with
  their state. The first-launch window (`OnboardingView`) shows the same list.

Preferences are `Setting<Value>` values: a `UserDefaults` key and a default.
Feature settings are namespaced as `feature.<id>.<name>`.

## System sources

| Feature | Source | Permission |
|---|---|---|
| Now Playing | MediaRemote (private) through `/usr/bin/perl` and `libNesosMediaRemoteBridge` (since macOS 15.4 only Apple-signed processes may read it) | none |
| Lyrics | lrclib.net (title, artist, album, duration are sent) | none, can be turned off. Answers stay in memory (`WebCache`) |
| Volume | CoreAudio | none |
| Brightness | DisplayServices (private), change notifications | none |
| Replace macOS indicators | Quartz event tap on the media keys | Accessibility |
| Battery | IOKit power sources | none |
| Bluetooth | IOBluetooth; battery through private selectors read with KVC | Bluetooth |
| Wi-Fi & VPN | NWPathMonitor, CoreWLAN, scoped proxy settings for VPN tunnels | Location, only to show the network name |
| Downloads & AirDrop | `Progress` subscribers on ~/Downloads (the progress Finder draws) | none |
| Shelf | SwiftUI drop destinations, `NSSharingService` for AirDrop | none |
| Calendar | EventKit | Calendars |
| Focus | `~/Library/DoNotDisturb/DB/*.json` | Full Disk Access |
| Screen Recording | `SLSIsScreenWatcherPresent` (private), polled every second; ⌃⌘⎋ stops the recorder of macOS | Accessibility, to stop |
| Screenshots | Spotlight query on `kMDItemIsScreenCapture` in the screenshot folder | none |
| External drives | `NSWorkspace` mount notifications | none |
| Lock Screen | `com.apple.screenIsUnlocked` distributed notification | none |
| Clipboard | `NSPasteboard` change count, polled twice a second | none |
| Calls | CoreAudio and CoreMediaIO "running somewhere" properties, the processes that run an input (a headset that only plays a sound runs too), input mute | none |
| Messages | Notification Center's database (`group.com.apple.usernoted`) | Full Disk Access |
| Favourites and playlists | AppleScript to Music | Automation (Music) |

Private APIs are loaded with `dlopen`; when one is missing the feature logs it
and stays idle. They rule out the Mac App Store.

The privacy strings live in `Sources/NesosApp/Info.plist`, which is embedded in
the binary by the linker (so `swift run` can ask for permissions) and copied
into `Nesos.app` by `scripts/build-app.sh`.

## Drag and drop

The panel lets clicks through outside the island, so it cannot see a drag by
itself. `IslandWindowController` watches `leftMouseDragged` globally; when the
drag pasteboard holds files and the pointer nears the notch, it calls
`controller.beginFileDrag()`. The expanded island then shows `DropZoneView`, one
tile per `DropTarget` of the running features. macOS never offers a drag to a
window of `NotchSpace`, so `FileCatcher`, a clear window in the ordinary Space,
takes the files in its place and tells which tile is under them.

## Window and Spaces

`IslandPanel` joins every Space, but that alone lets it slide with the Space
transition. `NotchSpace` creates a window-server space of its own, at the
highest level, and moves the panel into it (SkyLight, private): the island
stays still while you switch desktops and stays above full-screen apps. If
SkyLight's functions are missing, the collection behaviour is the fallback.

With "Hide over full-screen videos" on, `FullScreenSpace` asks SkyLight, each
time the Space changes, whether the island's display shows a full-screen one.
While it does, `FullScreenVideo` looks every second for an app whose window
fills the display and that holds a power assertion against display sleep. The
panel then turns transparent and lets every click through, instead of leaving
its Space.

## Appearance

`IslandAppearance` combines the look chosen in Settings (minimal black, glass,
classic) with the widget style: the one from System Settings › Appearance
(`com.apple.widgets` › `widgetAppearance`, re-read every few seconds) or one
forced in Nesos. Clear makes the open island glass with white content, Tinted
colours everything with the accent colour. The closed island always stays
black, to match the notch.

## Localisation

`Sources/NesosApp/Resources/Localizable.xcstrings` holds every string.
`scripts/update-strings.sh` adds new ones from the code; `scripts/build-app.sh`
compiles it into `Nesos.app`. `swift run` shows English. A new language goes in both
catalogs, in `CFBundleLocalizations` of `Info.plist` and in `WidgetWorkshop.environment`.
`TranslationTests` finds what is missing.
