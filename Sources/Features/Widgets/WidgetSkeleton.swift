import NesosKit
import SwiftUI

/// Where the value and the rows of a widget will be, until its script answers for the first time.
struct WidgetSkeleton: View {
    var isTall = false

    var body: some View {
        let layout = isTall ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            ValueSkeleton(height: 26).frame(width: 150, alignment: .leading)
            VStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: Corner.row, style: .continuous).fill(.surface(.card)).frame(height: 26)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .modifier(Breathing())
        .accessibilityElement()
        .accessibilityLabel(Text("Loading"))
    }
}

struct ValueSkeleton: View {
    let height: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Capsule().fill(.surface(.control)).frame(width: height * 3.4, height: height)
            Capsule().fill(.surface(.card)).frame(width: height * 4.4, height: 9)
        }
        .padding(.top, 4)
    }
}

struct Breathing: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.phaseAnimator([1, 0.45]) { view, opacity in view.opacity(opacity) } animation: { _ in .easeInOut(duration: 0.8) }
        }
    }
}
