import CoreGraphics
import SwiftUI

public struct PressStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

public struct RoundButton: View {
    let systemImage: String
    let help: LocalizedStringKey
    let size: CGFloat
    let tint: Color?
    let isTurning: Bool
    let action: () -> Void

    @State private var isHovering = false
    @State private var turns = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `isTurning` turns the symbol while something runs, always to the end of a turn.
    public init(systemImage: String, help: LocalizedStringKey, size: CGFloat = 30, tint: Color? = nil, isTurning: Bool = false, action: @escaping () -> Void) {
        self.systemImage = systemImage
        self.help = help
        self.size = size
        self.tint = tint
        self.isTurning = isTurning
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .rotationEffect(.degrees(turns * 360))
                .opacity(isTurning && reduceMotion ? 0.4 : 1)
                .contentTransition(.symbolEffect(.replace))
                .font(.system(size: size * 0.38, weight: .bold))
                .foregroundStyle(.ink(tint == nil && !isHovering ? .soft : .full))
                .frame(width: size, height: size)
                .background(tint.map { AnyShapeStyle($0.opacity(isHovering ? 1 : 0.85)) } ?? AnyShapeStyle(.surface(isHovering ? .raised : .control)), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(PressStyle())
        .onHover { isHovering = $0 }
        .animation(.snappy(duration: 0.15), value: isHovering)
        .help(help)
        .task(id: isTurning) {
            while isTurning, !reduceMotion, !Task.isCancelled {
                withAnimation(.linear(duration: 0.7)) { turns += 1 }
                try? await Task.sleep(for: .seconds(0.7))
            }
        }
    }
}

/// A button that answers for someone. It does nothing until the card has been
/// on screen for a moment, or while the Mac is locked.
public struct AnswerButton: View {
    /// Cards open by themselves: a click already on its way must not count.
    public static let delay = Duration.milliseconds(700)

    let title: LocalizedStringKey
    let shortcut: String?
    let isProminent: Bool
    let isReady: Bool
    let action: () -> Void

    public init(
        _ title: LocalizedStringKey, shortcut: String? = nil, isProminent: Bool = false, isReady: Bool, action: @escaping () -> Void
    ) {
        self.title = title
        self.shortcut = shortcut
        self.isProminent = isProminent
        self.isReady = isReady
        self.action = action
    }

    public var body: some View {
        Button {
            guard isReady, !ScreenLock.isLocked else { return }
            Feedback.play(.tick)
            action()
        } label: {
            HStack(spacing: 6) {
                Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if let shortcut {
                    Text(verbatim: shortcut).font(.system(size: 10, weight: .medium)).opacity(0.5)
                }
            }
            .foregroundStyle(isProminent ? .black : .white)
            .frame(maxWidth: .infinity)
            .frame(height: 30)
            .background(isProminent ? AnyShapeStyle(.white) : AnyShapeStyle(.surface(.control)), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(PressStyle())
        .opacity(isReady ? 1 : 0.45)
    }
}

public enum ScreenLock {
    public static var isLocked: Bool {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }
}

nonisolated public enum Invisibles {
    /// Shows the characters that could hide or reorder part of a text.
    public static func reveal(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            let category = scalar.properties.generalCategory
            let isHidden = [.control, .format, .lineSeparator, .paragraphSeparator, .privateUse, .unassigned].contains(category)
            if isHidden, scalar != "\n", scalar != "\t" {
                result.append(contentsOf: "⟨U+\(String(scalar.value, radix: 16, uppercase: true))⟩".unicodeScalars)
            } else {
                result.append(scalar)
            }
        }
        return String(result)
    }
}
