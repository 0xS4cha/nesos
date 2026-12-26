import SwiftUI

/// The setting chosen in the search of Settings.
public struct FoundSetting: Equatable, Sendable {
    public let name: String
    private let date = Date.now

    public init(_ name: String) { self.name = name }

    /// A row that comes back later, such as one that depends on another setting, must not show itself again.
    var isRecent: Bool { Date.now.timeIntervalSince(date) < 2 }
}

public extension EnvironmentValues {
    @Entry var foundSetting: FoundSetting?
}

public extension View {
    /// The search of Settings scrolls to this row, by its name, and the row blinks. The name is the one given to the search.
    func findable(_ name: LocalizedStringResource) -> some View {
        findable(name: String(localized: name))
    }

    func findable(name: String) -> some View {
        // Rows out of sight do not exist yet: only an identifier on the outside lets the page scroll to them.
        modifier(FindableSetting(name: name)).id(name)
    }
}

private struct FindableSetting: ViewModifier {
    let name: String

    @Environment(\.foundSetting) private var found
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isLit = false

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(.tint)
                    .opacity(isLit ? 0.35 : 0)
                    .padding(.horizontal, -8)
                    .padding(.vertical, -6)
            }
            .task(id: found) { await blink() }
    }

    private func blink() async {
        isLit = false
        guard let found, found.isRecent, found.name == name else { return }
        // The page scrolls first.
        try? await Task.sleep(for: .milliseconds(400))
        // Lit twice, or once without a blink.
        for time in reduceMotion ? [2000] : [350, 900] {
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { isLit = true }
            try? await Task.sleep(for: .milliseconds(time))
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { isLit = false }
            try? await Task.sleep(for: .milliseconds(250))
        }
    }
}
