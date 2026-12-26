import AppKit
import NesosKit
import SwiftUI

extension IslandActivity {
    static let suggestionKey = "suggestion"

    /// A few seconds after a copy, one click away from what it is for.
    static func suggestion(_ action: ClipAction, model: ClipboardModel) -> Self {
        IslandActivity(key: suggestionKey, priority: .critical, lifetime: .transient(.seconds(5)), compactWidth: 110) {
            SuggestionGlyph(action: action).frame(width: 18, height: 18)
        } trailing: {
            Text(verbatim: action.label).lineLimit(1).truncationMode(.middle)
        } expanded: {
            SuggestionCard(action: action, model: model)
        }
        .fitted(to: CardHeight.row)
        .hiddenOnLockScreen()
    }
}

extension ClipAction {
    var verb: LocalizedStringKey {
        switch self {
        case .link: "Open in the browser"
        case .mail: "Write a message"
        case .place: "Find in Maps"
        case .color: "Copy"
        }
    }

    fileprivate var title: LocalizedStringKey {
        switch self {
        case .link: "Link copied"
        case .mail: "Email address copied"
        case .place: "Address copied"
        case .color: "Colour copied"
        }
    }
}

struct Swatch: View {
    let color: ClipColor

    var body: some View {
        // Black and white need an edge.
        Circle().fill(color.color).overlay { Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1) }
    }
}

private struct SuggestionGlyph: View {
    let action: ClipAction

    var body: some View {
        if case .color(let color) = action {
            Swatch(color: color)
        } else {
            Image(systemName: action.systemImage).resizable().scaledToFit().foregroundStyle(.teal)
        }
    }
}

/// A button for each way to write a colour, but the one that was copied.
struct ColorCopies<Label: View>: View {
    let color: ClipColor
    let model: ClipboardModel
    @ViewBuilder let button: (String, @escaping () -> Void) -> Label

    var body: some View {
        ForEach(ClipColor.Format.allCases.filter { $0 != color.format }, id: \.self) { format in
            let text = color.text(as: format)
            button(text) { model.copy(text: text) }
        }
    }
}

private struct SuggestionCard: View {
    let action: ClipAction
    let model: ClipboardModel
    @State private var copied: String?

    var body: some View {
        ActivityCard(Text(action.title)) {
            if case .color(let color) = action {
                RoundedRectangle(cornerRadius: Corner.card, style: .continuous).fill(color.color)
                    .overlay { RoundedRectangle(cornerRadius: Corner.card, style: .continuous).strokeBorder(.white.opacity(0.25), lineWidth: 1) }
            } else {
                CardIcon(systemImage: action.systemImage, tint: .teal)
            }
        } detail: {
            Text(verbatim: copied ?? action.label).contentTransition(.opacity)
        } actions: {
            if case .color(let color) = action {
                VStack(alignment: .trailing, spacing: 6) {
                    ColorCopies(color: color, model: model) { text, copy in
                        ColorButton(text: text, isCopied: copied == text) {
                            copy()
                            withAnimation(.snappy(duration: 0.2)) { copied = text }
                        }
                    }
                }
            } else if let link = action.destination {
                RoundButton(systemImage: "arrow.up.right", help: action.verb, size: 40, tint: .teal) { NSWorkspace.shared.open(link) }
            }
        }
    }
}

private struct ColorButton: View {
    let text: String
    let isCopied: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(verbatim: text).monospacedDigit()
                Image(systemName: isCopied ? "checkmark" : "doc.on.doc").foregroundStyle(isCopied ? .green : .secondary)
            }
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(.surface(.control), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(PressStyle())
        .help("Copy \(text)")
    }
}
