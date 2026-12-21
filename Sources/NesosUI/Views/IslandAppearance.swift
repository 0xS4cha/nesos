import AppKit
import NesosKit
import SwiftUI

struct IslandAppearance: Equatable {
    enum Colouring: Equatable {
        case full
        case white
        case tinted
    }

    var look: IslandLook
    var widgetStyle: WidgetStyle

    var usesGlass: Bool { look == .glass || widgetStyle == .clear }
    var colouring: Colouring {
        switch widgetStyle {
        case .clear: .white
        case .tinted: .tinted
        default: .full
        }
    }
    var showsOutline: Bool { look == .classic && colouring == .full }
    var fontDesign: Font.Design { look == .classic ? .default : .rounded }
}

@MainActor
@Observable
final class SystemWidgetStyleMonitor {
    private(set) var style = WidgetStyle.system
    @ObservationIgnored private var task: Task<Void, Never>?

    init() {
        task = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                let style = WidgetStyle.system
                if self?.style != style { self?.style = style }
            }
        }
    }

    isolated deinit { task?.cancel() }
}

extension View {
    @ViewBuilder
    func colouring(_ colouring: IslandAppearance.Colouring) -> some View {
        switch colouring {
        case .full:
            self
        case .white:
            saturation(0).brightness(0.15)
        case .tinted:
            saturation(0).brightness(0.1).colorMultiply(Color(nsColor: .controlAccentColor))
        }
    }

    @ViewBuilder
    func islandGlass(in shape: IslandShape) -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular.tint(.black.opacity(0.35)), in: shape)
        } else {
            background(.ultraThinMaterial, in: shape)
        }
    }
}
