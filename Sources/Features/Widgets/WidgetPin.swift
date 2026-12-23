import AppKit
import NesosKit
import SwiftUI

/// What a widget shows in the closed island.
struct WidgetPin: Equatable {
    static let key = "pinned"

    let file: String
    let title: String
    let icon: String
    let color: WidgetColor
    let text: String
    let until: Date?
    let caption: String?
    /// The last run failed: the value is the one from before.
    let isOld: Bool

    init(file: String, name: String, content: WidgetContent?, hasFailed: Bool) {
        self.file = file
        title = content?.title?.text ?? name
        icon = content == nil && hasFailed ? "exclamationmark.triangle.fill" : Symbol.valid(content?.icon) ?? "curlybraces"
        color = content == nil && hasFailed ? .orange : content?.color ?? .white
        text = content?.glance ?? "–"
        until = content?.glanceUntil
        caption = content?.caption?.text
        isOld = hasFailed
    }

    var activity: IslandActivity {
        IslandActivity(key: Self.key, priority: .ambient) {
            Image(systemName: icon).foregroundStyle(color.tint)
        } trailing: {
            WidgetValue(text, until: until)
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .opacity(isOld ? 0.5 : 1)
                .contentTransition(.numericText())
        }
        .peek { Text(verbatim: [title, caption].compactMap { $0 }.joined(separator: " · ")) }
        .opening(page: FeatureID("widgets/\(file)"))
    }
}

/// The pinned widget on the lock screen: its value, and nothing of its rows.
struct PinCard: View {
    let pin: WidgetPin
    let content: WidgetContent?

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: pin.icon).font(.system(size: 26)).foregroundStyle(pin.color.tint).frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: pin.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                if let caption = pin.caption { Text(verbatim: caption).font(.system(size: 13)).foregroundStyle(.white.opacity(0.65)) }
                if let progress = content?.progress { LevelGauge(value: progress, tint: pin.color.tint).padding(.top, 6) }
            }
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            WidgetValue(content?.value?.text ?? pin.text, until: content?.until?.date ?? pin.until)
                .font(.system(size: 30, weight: .light)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                .opacity(pin.isOld ? 0.5 : 1)
        }
    }
}
