import Foundation
import ImageIO
import NesosKit
import SwiftUI
import UniformTypeIdentifiers

/// The address of an image. Nesos downloads it itself: only over https.
nonisolated struct WidgetPicture: Decodable, Equatable, Sendable {
    let url: URL

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let url = URL(string: try container.decode(String.self)), WidgetImages.isAllowed(url, on: nil) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Only https images work.")
        }
        self.url = url
    }
}

/// The images of the widgets on screen. Kept in memory only, and small.
@MainActor
@Observable
final class WidgetImages {
    nonisolated static let maximumBytes = 2 << 20
    /// Twice the largest place an image has, for Retina displays.
    nonisolated static let maximumPixels = 320
    /// A small file can hold a huge image: this is what decoding it may cost.
    nonisolated static let maximumArea = 40_000_000
    static let maximumCount = 48
    /// Then it is asked again: a camera keeps its address.
    static let lifetime: TimeInterval = 3600
    /// One that failed waits this long.
    static let patience: TimeInterval = 300

    private struct Entry {
        var image: CGImage?
        var date: Date
    }

    private var entries: [URL: Entry] = [:]
    @ObservationIgnored private var loading: [URL: Task<Void, Never>] = [:]
    @ObservationIgnored private let session: URLSession

    init(session: URLSession = WidgetImages.makeSession()) { self.session = session }

    /// No cookies, nothing on disk, and few at once.
    nonisolated static func makeSession(_ configuration: URLSessionConfiguration = .ephemeral) -> URLSession {
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.httpMaximumConnectionsPerHost = 4
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        configuration.httpAdditionalHeaders = ["User-Agent": "Nesos"]
        return URLSession(configuration: configuration)
    }

    /// `hosts` are the sites the widget declares. Nil for the user's own scripts, which declare nothing.
    nonisolated static func isAllowed(_ url: URL, on hosts: Set<String>?) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host()?.lowercased(), !host.isEmpty,
              url.user() == nil, url.password() == nil, url.port == nil || url.port == 443 else { return false }
        return hosts?.contains(host) ?? true
    }

    /// Asks for nothing: what is there is drawn, even an old one while the next comes.
    func image(_ url: URL, on hosts: Set<String>?) -> CGImage? {
        Self.isAllowed(url, on: hosts) ? entries[url]?.image : nil
    }

    func load(_ url: URL, on hosts: Set<String>?, at now: Date = .now) async {
        guard Self.isAllowed(url, on: hosts) else { return }
        if let entry = entries[url], (0..<(entry.image == nil ? Self.patience : Self.lifetime)).contains(now.timeIntervalSince(entry.date)) { return }
        // The same image twice on a page is one download. It goes on when a view leaves: another may wait for it.
        let task = loading[url] ?? Task { [session] in
            let image = await Self.fetch(url, on: hosts, with: session)
            loading[url] = nil
            entries[url] = Entry(image: image ?? entries[url]?.image, date: image == nil && entries[url]?.image != nil ? now - Self.lifetime + Self.patience : now)
            while entries.count > Self.maximumCount, let oldest = entries.min(by: { $0.value.date < $1.value.date })?.key { entries[oldest] = nil }
        }
        loading[url] = task
        await task.value
    }

    func clear() {
        loading.values.forEach { $0.cancel() }
        entries = [:]
    }

    @concurrent
    nonisolated static func fetch(_ url: URL, on hosts: Set<String>?, with session: URLSession) async -> CGImage? {
        do {
            let (bytes, response) = try await session.bytes(for: URLRequest(url: url), delegate: Guard(hosts: hosts))
            guard (response as? HTTPURLResponse)?.statusCode == 200, response.expectedContentLength <= maximumBytes else {
                bytes.task.cancel()
                return nil
            }
            var data = Data()
            data.reserveCapacity(max(Int(response.expectedContentLength), 0))
            for try await byte in bytes {
                data.append(byte)
                if data.count > maximumBytes {
                    bytes.task.cancel()
                    return nil
                }
            }
            return decode(data)
        } catch {
            return nil
        }
    }

    /// Only common formats, drawn small at once: the full size never stays in memory.
    nonisolated static func decode(_ data: Data) -> CGImage? {
        let formats: [UTType] = [.jpeg, .png, .webP, .gif, .heic]
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let type = CGImageSourceGetType(source), formats.contains(where: { $0.identifier == type as String }),
              let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = facts[kCGImagePropertyPixelWidth] as? Int, let height = facts[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= maximumArea, height <= maximumArea, width * height <= maximumArea else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: maximumPixels,
        ] as CFDictionary)
    }

    /// A redirection must not lead where the widget could not go.
    private nonisolated final class Guard: NSObject, URLSessionTaskDelegate {
        let hosts: Set<String>?
        init(hosts: Set<String>?) { self.hosts = hosts }

        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
            completionHandler: @escaping @Sendable (URLRequest?) -> Void
        ) {
            completionHandler(request.url.map { isAllowed($0, on: hosts) } == true ? request : nil)
        }
    }
}

/// Where the images of one widget come from. Without it, such as in the previews of the gallery, nothing is downloaded.
struct WidgetImageSource {
    let store: WidgetImages
    let hosts: Set<String>?
}

extension EnvironmentValues {
    @Entry var widgetImages: WidgetImageSource?
}

/// An image, or a grey place while it is not there.
struct WidgetImage: View {
    let url: URL
    let maximumWidth: CGFloat
    let height: CGFloat
    let radius: CGFloat
    /// Cuts the sides of a wide one instead of making it smaller.
    var isCut = false

    @Environment(\.widgetImages) private var source

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Group {
            if let image = source.flatMap({ $0.store.image(url, on: $0.hosts) }) {
                let ratio = CGFloat(image.width) / CGFloat(max(image.height, 1))
                let width = min(max(height * ratio, height / 2), maximumWidth)
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: width, height: isCut ? height : min(height, max(width / ratio, height / 4)))
                    .clipShape(shape)
            } else {
                shape.fill(.surface(.card))
                    .overlay { Image(systemName: "photo").font(.system(size: height / 3)).foregroundStyle(.ink(.faint)) }
                    .frame(width: min(height * 1.5, maximumWidth), height: height)
            }
        }
        .accessibilityHidden(true)
        .task(id: url) {
            guard let source else { return }
            // While it stays on screen, an old one is replaced.
            while !Task.isCancelled {
                await source.store.load(url, on: source.hosts)
                try? await Task.sleep(for: .seconds(WidgetImages.patience))
            }
        }
    }
}
