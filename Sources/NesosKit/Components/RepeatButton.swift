import SwiftUI

public struct RepeatButton<Label: View>: View {
    let action: () -> Void
    let label: Label

    @State private var repeating: Task<Void, Never>?

    public init(action: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        self.action = action
        self.label = label()
    }

    public var body: some View {
        label
            .contentShape(.rect)
            .scaleEffect(repeating == nil ? 1 : 0.9)
            .animation(.snappy(duration: 0.15), value: repeating == nil)
            .onLongPressGesture(minimumDuration: .infinity, perform: {}) { pressing in
                repeating?.cancel()
                repeating = nil
                guard pressing else { return }
                action()
                repeating = Task {
                    try? await Task.sleep(for: .milliseconds(400))
                    var interval = 160.0
                    while !Task.isCancelled {
                        action()
                        try? await Task.sleep(for: .milliseconds(interval))
                        interval = max(interval * 0.85, 35)
                    }
                }
            }
            // Gone while pressed, it never hears that the finger left.
            .onDisappear { repeating?.cancel() }
    }
}
