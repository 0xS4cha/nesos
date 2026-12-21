import AppKit
import NesosKit
import SwiftUI

enum ColorFormat: String, CaseIterable {
    case hex, rgb, hsl
}

@MainActor
@Observable
final class ColorPickerModel {
    static let history = Setting.feature("toolbox", "colors", default: [String]())
    static let format = Setting.feature("toolbox", "colorFormat", default: ColorFormat.hex.rawValue)

    private(set) var colors: [String] = ColorPickerModel.history.value
    @ObservationIgnored var context: IslandContext?

    func pick() {
        NSColorSampler().show { [weak self] color in
            guard let color, let hex = color.hex else { return }
            MainActor.assumeIsolated { self?.picked(hex) }
        }
    }

    func copy(_ hex: String) {
        let text = Self.formatted(hex, as: ColorFormat(rawValue: Self.format.value) ?? .hex)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        context?.present(.picked(hex: hex, text: text))
        Feedback.play(.tick)
    }

    func clear() {
        colors = []
        Self.history.value = []
    }

    private func picked(_ hex: String) {
        colors.removeAll { $0 == hex }
        colors.insert(hex, at: 0)
        colors = Array(colors.prefix(8))
        Self.history.value = colors
        copy(hex)
    }

    static func formatted(_ hex: String, as format: ColorFormat) -> String {
        guard let (r, g, b) = components(hex) else { return hex }
        switch format {
        case .hex:
            return hex
        case .rgb:
            return "rgb(\(Int(r * 255)), \(Int(g * 255)), \(Int(b * 255)))"
        case .hsl:
            let high = max(r, g, b), low = min(r, g, b)
            let lightness = (high + low) / 2
            let delta = high - low
            guard delta > 0 else { return "hsl(0, 0%, \(Int((lightness * 100).rounded()))%)" }
            let saturation = delta / (1 - abs(2 * lightness - 1))
            var hue: Double
            switch high {
            case r: hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6)
            case g: hue = (b - r) / delta + 2
            default: hue = (r - g) / delta + 4
            }
            hue = (hue * 60 + 360).truncatingRemainder(dividingBy: 360)
            return "hsl(\(Int(hue.rounded())), \(Int((saturation * 100).rounded()))%, \(Int((lightness * 100).rounded()))%)"
        }
    }

    static func components(_ hex: String) -> (Double, Double, Double)? {
        guard hex.hasPrefix("#"), hex.count == 7, let value = Int(hex.dropFirst(), radix: 16) else { return nil }
        return (Double(value >> 16 & 0xFF) / 255, Double(value >> 8 & 0xFF) / 255, Double(value & 0xFF) / 255)
    }

    static func color(_ hex: String) -> Color {
        guard let (r, g, b) = components(hex) else { return .clear }
        return Color(.sRGB, red: r, green: g, blue: b)
    }
}

extension NSColor {
    nonisolated var hex: String? {
        guard let srgb = usingColorSpace(.sRGB) else { return nil }
        func byte(_ value: CGFloat) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(srgb.redComponent), byte(srgb.greenComponent), byte(srgb.blueComponent))
    }
}

private extension IslandActivity {
    static func picked(hex: String, text: String) -> Self {
        IslandActivity(key: "color", priority: .critical, lifetime: .transient(.seconds(2)), compactWidth: 120) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 5)
                    .fill(ColorPickerModel.color(hex))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.white.opacity(0.3)))
                    .frame(width: 18, height: 18)
                Text(text).lineLimit(1).minimumScaleFactor(0.7)
            }
        } trailing: {
            Label("Copied", systemImage: "checkmark")
                .labelStyle(.iconOnly)
                .foregroundStyle(.green)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}
