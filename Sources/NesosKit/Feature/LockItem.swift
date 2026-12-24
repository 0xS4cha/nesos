import SwiftUI

/// What a feature shows on the lock screen: a card, or a round glyph beside the card of another.
public struct LockItem: Identifiable {
    /// The first of these with something to show gets the card.
    public enum Rank: Int, Sendable {
        case call, timer, music, event, widget
    }

    public static let cardSize = CGSize(width: 380, height: 104)
    public static let glyphSize: CGFloat = 48

    public let id: FeatureID
    public let rank: Rank
    public let title: String
    public let glyph: AnyView
    public let card: AnyView

    public init(id: FeatureID, rank: Rank, title: String, @ViewBuilder glyph: () -> some View, @ViewBuilder card: () -> some View) {
        self.id = id
        self.rank = rank
        self.title = title
        self.glyph = AnyView(glyph())
        self.card = AnyView(card())
    }
}

/// A round button of a lock screen card.
public struct LockButton: View {
    let systemImage: String
    let help: LocalizedStringKey
    let tint: Color?
    let action: () -> Void

    public init(systemImage: String, help: LocalizedStringKey, tint: Color? = nil, action: @escaping () -> Void) {
        self.systemImage = systemImage
        self.help = help
        self.tint = tint
        self.action = action
    }

    public var body: some View {
        Button {
            Feedback.play(.tick)
            action()
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(tint.map { AnyShapeStyle($0.opacity(0.85)) } ?? AnyShapeStyle(.surface(.control)), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(PressStyle())
        .help(help)
    }
}
