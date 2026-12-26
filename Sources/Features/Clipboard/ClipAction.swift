import Foundation
import SwiftUI

/// What can be done at once with a copied text, when the whole of it is one thing.
nonisolated enum ClipAction: Equatable, Sendable {
    case link(URL)
    case mail(String)
    case place(String)
    case color(ClipColor)

    /// Beyond this it is a text, and not worth reading through.
    private static let maximumLength = 2000
    private static let maximumPlaceLength = 200

    init?(_ whole: String) {
        guard whole.utf16.count <= Self.maximumLength else { return nil }
        let text = whole.trimmingCharacters(in: .whitespacesAndNewlines)
        if let color = ClipColor(text) {
            self = .color(color)
        } else if let link = Self.link(text) {
            self = .link(link)
        } else if text.utf16.count <= Self.maximumPlaceLength, let found = Self.detected(in: text) {
            self = found
        } else {
            return nil
        }
    }

    /// Only what opens in a browser: another kind of link could start any app. "main.rs" is no site either.
    private static func link(_ text: String) -> URL? {
        guard !text.contains(where: \.isWhitespace) else { return nil }
        let lower = text.lowercased()
        let address = lower.hasPrefix("www.") ? "https://" + text : text
        guard lower.hasPrefix("https://") || lower.hasPrefix("http://") || lower.hasPrefix("www."),
              let url = URL(string: address), let host = url.host(), host.contains(".") || host == "localhost" else { return nil }
        return url
    }

    private static func detected(in text: String) -> Self? {
        let types: NSTextCheckingResult.CheckingType = [.link, .address]
        let whole = NSRange(text.startIndex..., in: text)
        guard let detector = try? NSDataDetector(types: types.rawValue),
              let match = detector.firstMatch(in: text, range: whole), match.range == whole else { return nil }
        if match.resultType == .address { return .place(text.split(whereSeparator: \.isNewline).joined(separator: ", ")) }
        if let url = match.url, url.scheme == "mailto", text.contains("@"), !text.lowercased().hasPrefix("mailto:") { return .mail(text) }
        return nil
    }

    var systemImage: String {
        switch self {
        case .link: "link"
        case .mail: "envelope.fill"
        case .place: "mappin.and.ellipse"
        case .color: "paintpalette.fill"
        }
    }

    /// What it opens. A colour opens nothing.
    var destination: URL? {
        switch self {
        case .link(let url): return url
        case .mail(let address):
            var link = URLComponents()
            link.scheme = "mailto"
            link.path = address
            return link.url
        case .place(let place):
            var link = URLComponents()
            link.scheme = "maps"
            link.host = ""
            link.queryItems = [URLQueryItem(name: "q", value: place)]
            return link.url
        case .color: return nil
        }
    }

    /// Short enough for the side of the notch. Nothing of a link after its site: the rest may be private.
    var label: String {
        switch self {
        case .link(let url):
            let host = url.host() ?? ""
            return host.lowercased().hasPrefix("www.") ? String(host.dropFirst(4)) : host
        case .mail(let address): return address
        case .place(let place): return place
        case .color(let color): return color.hex
        }
    }
}

nonisolated struct ClipColor: Equatable, Sendable {
    enum Format: CaseIterable, Sendable { case hex, rgb, hsl }

    /// From 0 to 1.
    let red, green, blue: Double
    /// How it was written.
    let format: Format

    init?(_ text: String) {
        let text = text.lowercased()
        if text.hasPrefix("#") {
            var digits = String(text.dropFirst())
            guard [3, 6, 8].contains(digits.count), digits.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
            if digits.count == 3 { digits = digits.map { "\($0)\($0)" }.joined() }
            guard let value = UInt32(digits.prefix(6), radix: 16) else { return nil }
            (red, green, blue) = (Double(value >> 16 & 255) / 255, Double(value >> 8 & 255) / 255, Double(value & 255) / 255)
            format = .hex
        } else if let match = text.wholeMatch(of: /(rgb|hsl)a?\(\s*([0-9.]+)(?:deg)?[\s,]+([0-9.]+)(%?)[\s,]+([0-9.]+)(%?)\s*(?:[,\/]\s*[0-9.]+%?\s*)?\)/),
                  let a = Double(match.2), let b = Double(match.3), let c = Double(match.5) {
            if match.1 == "rgb" {
                guard match.4.isEmpty, match.6.isEmpty, max(a, b, c) <= 255 else { return nil }
                (red, green, blue) = (a / 255, b / 255, c / 255)
                format = .rgb
            } else {
                guard a <= 360, max(b, c) <= 100 else { return nil }
                let light = c / 100, spread = b / 100 * min(light, 1 - light)
                func part(_ shift: Double) -> Double {
                    let place = (shift + a / 30).truncatingRemainder(dividingBy: 12)
                    return light - spread * max(-1, min(place - 3, 9 - place, 1))
                }
                (red, green, blue) = (part(0), part(8), part(4))
                format = .hsl
            }
        } else {
            return nil
        }
    }

    var hex: String { text(as: .hex) }
    var color: Color { Color(red: red, green: green, blue: blue) }

    func text(as format: Format) -> String {
        let bytes = [red, green, blue].map { Int(($0 * 255).rounded()) }
        switch format {
        case .hex:
            return "#" + bytes.map { String(format: "%02X", $0) }.joined()
        case .rgb:
            return "rgb(\(bytes[0]), \(bytes[1]), \(bytes[2]))"
        case .hsl:
            let high = max(red, green, blue), low = min(red, green, blue), light = (high + low) / 2, spread = high - low
            guard spread > 0 else { return "hsl(0, 0%, \(Int((light * 100).rounded()))%)" }
            let turn = high == red ? (green - blue) / spread : high == green ? (blue - red) / spread + 2 : (red - green) / spread + 4
            let hue = Int(((turn < 0 ? turn + 6 : turn) * 60).rounded()) % 360
            let saturation = spread / (1 - abs(2 * light - 1))
            return "hsl(\(hue), \(Int((saturation * 100).rounded()))%, \(Int((light * 100).rounded()))%)"
        }
    }
}
