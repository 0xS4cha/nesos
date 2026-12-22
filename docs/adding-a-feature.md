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
  (green charging, orange timer, the artwork's colour for music);
  `compactWidth:` widens the side slots for text such as "Charging".
- Pick a priority: `.low` ambient, `.normal` default, `.high` needs attention,
  `.critical` short alerts. Use `lifetime: .transient(.seconds(3))` for HUD-style events.
- Need a button in the island while nothing is live? Return a view from
  `makeHomeWidget()`. `TimerFeature` shows how to send commands from the view
  back into `run(in:)` through an `AsyncStream`.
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
