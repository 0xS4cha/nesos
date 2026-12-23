import Foundation

/// A link that opens Nesos, such as `nesos://widget/weather`. Any site can write one, so a link
/// only names something to show: it never carries code or an address, and never installs anything.
public enum NesosLink: Equatable, Sendable {
    /// A widget of the gallery, by its id.
    case widget(String)

    public init?(_ url: URL) {
        guard let match = url.absoluteString.wholeMatch(of: /nesos:\/\/widget\/([a-z0-9][a-z0-9-]{0,40})\/?/) else { return nil }
        self = .widget(String(match.1))
    }
}
