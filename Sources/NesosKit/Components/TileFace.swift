import SwiftUI

/// The usual look of a block: a symbol and a name, then what matters in large.
public struct TileFace<Value: View>: View {
    let systemImage: String
    let tint: Color
    let title: Text
    let detail: Text?
    let value: Value

    public init(systemImage: String, tint: Color, title: Text, detail: Text? = nil, @ViewBuilder value: () -> Value) {
        self.systemImage = systemImage
        self.tint = tint
        self.title = title
        self.detail = detail
        self.value = value()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Image(systemName: systemImage).foregroundStyle(tint)
                title.foregroundStyle(.white.opacity(0.6))
            }
            .font(.system(size: 11, weight: .semibold))
            .lineLimit(1)
            Spacer(minLength: 0)
            value
                .font(.system(size: 19, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let detail {
                detail
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .contentShape(.rect)
    }
}
