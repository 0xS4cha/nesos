# Adding a feature

A feature is a module in `Sources/Features/<Name>` with one type that
conforms to `IslandFeature`. Three steps.

## 1. Create the module

```
Sources/Features/Weather/WeatherFeature.swift
```

Add the name to the `features` list in `Package.swift`:

```swift
let features = [
    "NowPlaying", "Volume", …, "Messages", "Weather",
]
```

The module is called `FeatureWeather` and depends on `NesosKit` and `NesosSystem`.

## 2. Implement `IslandFeature`

```swift
import NesosKit
import SwiftUI

public final class WeatherFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "weather", name: "Weather", systemImage: "cloud.sun",
        category: .tools, tint: .cyan   // its section and icon colour in Settings
    )

    public init() {}

    public func run(in context: IslandContext) async {
        for await forecast in WeatherService.updates() {   // any AsyncSequence
            context.present(IslandActivity(key: "now", priority: .low) {
                Image(systemName: forecast.symbol)
            } trailing: {
                Text(forecast.temperature, format: .measurement(width: .narrow))
            } expanded: {
                ForecastView(forecast: forecast)
            })
        }
    }
}
```

Rules:

- Do the work in `run(in:)` and return when the task is cancelled.
  `for await` over an `AsyncStream` does that for free.
- Present again with the same `key` to update. Use another key for another activity.
- Style it: `accent:` outlines the island and should tint your views
  (green charging, orange timer, the artwork's colour for music).
- Beside the notch: a tinted glyph on the left, a short white value on the right. Both sides
  take the width of the larger one, so that the island stays centred and hides as little of the menu bar
  as it can. `compactWidth:` is the most a side can take, for a text that could grow.
- A name, a title, a sentence? It does not go beside the notch: put it in `.peek { … }` and add `.announcing()`.
  The line shows under the notch while a transient activity lasts, or for the first four seconds of a lasting one.
- Something that progresses? `RingIcon` draws the glyph in a ring, from a level or between two dates.
- Pick a priority: `.low` ambient, `.normal` default, `.high` needs attention,
  `.critical` short alerts. Use `lifetime: .transient(.seconds(3))` for HUD-style events.
- Need a button in the island while nothing is live? Return a view from
  `makeHomeWidget()`. `TimerFeature` shows how to send commands from the view
  back into `run(in:)` through an `AsyncStream`.
- The open island should be as tall as what it shows. Build the page with `ActivityCard` and add
  `.fitted(to: CardHeight.row)` to the activity; for a home widget, return `pageHeight`. `CardHeight.list` works
  it out for rows (see `ClipboardFeature`).
- Nothing to show yet? Use `EmptyPage`, which says what comes here and can offer a button. When there is nothing
  to say either, return true from `isPageIdle` and the island skips the page (see `GitHubFeature`).
- Something in both the closed and the open view, such as an artwork? Mark it with
  `.islandHero("weather.symbol")` in both, and say how to draw it on the way with
  `.hero("weather.symbol") { phase in … }` on the activity (see `CallsFeature`).
- One line worth reading without opening? Add `.peek { … }` to the activity.
- Worth seeing while the Mac is locked? Return a `LockItem` from `makeLockItems()`: a card, and the round
  glyph that stands for it when another card is in front (see `TimerFeature`). Anyone can see it.
  Add `.hiddenOnLockScreen()` to an activity that others must not see beside the notch.
- Something to keep in sight under the closed island? `.banner(width:height:) { … }` (see `TeleprompterFeature`). It holds
  the island, so keep it for what the user started.
- Good or bad news? `.arriving(with: .wave)` or `.shake`. `DrawnCheck`, `RingingBell`
  and `CountdownText` are ready to use, and stay still with Reduce Motion. In the
  closed island, use `CountdownText(until:isQuiet: true)`: rolling every second is costly.
- A block for the home page? Return it from `makeHomeTiles()`, drawn with `TileFace`
  in two sizes (see `BatteryFeature`). Its id is saved in the user's settings.
- A short HUD for a changing level? `context.present(.level(value:systemImage:))`
  is all `VolumeFeature` and `BrightnessFeature` do.
- Several pages, or a number that changes? Return them from `makeHomePages()` instead (see `WidgetsFeature`).
- Need a command line tool? `CommandRunner` in `NesosSystem` runs it with a time limit, and without lending it Nesos's permissions.
- An action worth a keyboard shortcut? Return it from `commands` (see `TimerFeature`).
- Views can observe your own `@Observable` model (see `NowPlayingModel`): present
  once and the island updates live.
- Accept files? Return `DropTarget`s from `makeDropTargets()` (see `ShelfFeature`).
- Driven by the user rather than a system stream? Store the context and
  `await untilCancelled()` at the end of `run(in:)`.
- Need a system API another feature also uses? Put it in `NesosSystem`.
- Good news, bad news, a question? `.mood(.cheering)`, `.mood(.hiding)` or `.mood(.asking)` on the activity
  tells the companion. It decides on its own when to come out.
- A form is not enough? `makeHub(host:)` gives the feature a page of its own in Settings (see `WidgetsFeature`).
- Need a permission? Return it from `permissions`: it shows in the first-launch
  window and in Settings › Permissions (see `CalendarFeature`).
- New strings? Run `scripts/update-strings.sh` and translate them in the catalog.
- Wrap system callbacks (C APIs, delegates) in a `nonisolated` type that
  exposes an `AsyncStream`, as `BatteryMonitor` does.

## Optional: settings

Declare a `Setting`, read it in `run(in:)`, and return a view bound to it:

```swift
static let unit = Setting.feature("weather", "unit", default: "celsius")

public func makeSettingsView() -> AnyView? {
    AnyView(WeatherSettings())
}

private struct WeatherSettings: View {
    @AppStorage(WeatherFeature.unit.key) private var unit = WeatherFeature.unit.defaultValue
    var body: some View {
        Picker("Unit", selection: $unit) { /* ... */ }
    }
}
```

The view appears under the feature's switch in Settings › Features.

## 3. Register it

In `Sources/NesosApp/FeatureCatalog.swift`:

```swift
[
    BatteryFeature(),
    TimerFeature(),
    WeatherFeature(),
]
```

Then `swift build && swift run Nesos`.

## 4. Keep it light

- Something that moves all the time, such as an equalizer, belongs in a `LayerMotion`: Core
  Animation plays it alone. The same thing in a `TimelineView` with a `Canvas` took 6 % of a core
  and 50 MB.
- Prefer a notification of the system to a loop that checks. If you must check, do the cheap
  test first and the slow one only when it passes.
- `scripts/measure.sh` tells what Nesos costs in a few situations, and `scripts/measure.sh weather`
  what your feature costs alone. Keep the mouse still meanwhile. It should be at 0 % at rest.
