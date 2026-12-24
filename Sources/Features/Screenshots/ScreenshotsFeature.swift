import AppKit
import NesosKit
import QuickLookThumbnailing
import SwiftUI

public final class ScreenshotsFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "screenshots",
        name: "Screenshots",
        systemImage: "camera.viewfinder",
        summary: "Your latest screenshots and recordings, to copy, share or drag away.",
        category: .files,
        tint: .mint
    )

    private let model = ScreenshotsModel()

    public init() {}

    public func makeHomeWidget() -> AnyView? {
        AnyView(ScreenshotsPage(model: model))
    }

    public var pageHeight: CGFloat? { model.shots.isEmpty ? CardHeight.row : 150 }

    public func run(in context: IslandContext) async {
        for await url in ScreenshotWatcher.newCaptures() {
            let shot = await model.add(url)
            context.present(.captured(shot, model: model))
        }
    }
}

struct Screenshot: Identifiable {
    let url: URL
    let thumbnail: NSImage?
    var id: URL { url }
    var isVideo: Bool { ["mov", "mp4"].contains(url.pathExtension.lowercased()) }
}

@MainActor
@Observable
final class ScreenshotsModel {
    private(set) var shots: [Screenshot] = []
    private static let limit = 8

    func add(_ url: URL) async -> Screenshot {
        let shot = Screenshot(url: url, thumbnail: await Self.thumbnail(for: url))
        shots.removeAll { $0.url == url }
        shots.insert(shot, at: 0)
        shots = Array(shots.prefix(Self.limit))
        return shot
    }

    func copy(_ shot: Screenshot) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        var items: [any NSPasteboardWriting] = [shot.url as NSURL]
        if !shot.isVideo, let image = NSImage(contentsOf: shot.url) { items.append(image) }
        pasteboard.writeObjects(items)
    }

    func trash(_ shot: Screenshot) {
        try? FileManager.default.trashItem(at: shot.url, resultingItemURL: nil)
        shots.removeAll { $0.url == shot.url }
    }

    private static func thumbnail(for url: URL) async -> NSImage? {
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: CGSize(width: 240, height: 160),
            scale: 2,
            representationTypes: .thumbnail
        )
        guard let cgImage = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage
        else { return nil }
        return NSImage(cgImage: cgImage, size: .zero)
    }
}

enum ScreenshotWatcher {
    static var folder: URL {
        if let path = CFPreferencesCopyAppValue("location" as CFString, "com.apple.screencapture" as CFString) as? String {
            return URL(filePath: (path as NSString).expandingTildeInPath, directoryHint: .isDirectory)
        }
        return URL.desktopDirectory
    }

    static func newCaptures() -> AsyncStream<URL> {
        AsyncStream { continuation in
            let query = NSMetadataQuery()
            query.predicate = NSPredicate(format: "kMDItemIsScreenCapture == 1")
            query.searchScopes = [folder]
            let token = NotificationCenter.default.addObserver(
                forName: .NSMetadataQueryDidUpdate,
                object: query,
                queue: .main
            ) { note in
                let added = note.userInfo?[NSMetadataQueryUpdateAddedItemsKey] as? [NSMetadataItem] ?? []
                for item in added {
                    if let path = item.value(forAttribute: NSMetadataItemPathKey) as? String {
                        continuation.yield(URL(filePath: path))
                    }
                }
            }
            query.start()
            nonisolated(unsafe) let running = (query, token)
            continuation.onTermination = { _ in
                Task { @MainActor in
                    running.0.stop()
                    NotificationCenter.default.removeObserver(running.1)
                }
            }
        }
    }
}

private extension IslandActivity {
    static func captured(_ shot: Screenshot, model: ScreenshotsModel) -> Self {
        IslandActivity(
            key: "capture",
            priority: .critical,
            lifetime: .transient(.seconds(5)),
            accent: .white,
            compactWidth: 96
        ) {
            Thumbnail(shot: shot)
                .frame(width: 30, height: 20)
        } trailing: {
            Text(shot.isVideo ? "Recording" : "Screenshot")
                .foregroundStyle(.ink(.strong))
        } expanded: {
            ScreenshotsPage(model: model)
        }
        .hiddenOnLockScreen()
    }
}

private struct ScreenshotsPage: View {
    let model: ScreenshotsModel

    var body: some View {
        if model.shots.isEmpty {
            EmptyPage(systemImage: "camera.viewfinder", text: "Screenshots you take appear here") {
                CardButton("Take One") { Self.openScreenshotApp() }
            }
        } else {
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(model.shots) { shot in
                        ShotTile(shot: shot, model: model)
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .scrollIndicators(.never)
        }
    }

    /// The panel of macOS, as with ⇧⌘5. Nesos needs no permission for it.
    private static func openScreenshotApp() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.screenshot.launcher") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}

private struct ShotTile: View {
    let shot: Screenshot
    let model: ScreenshotsModel

    var body: some View {
        VStack(spacing: 8) {
            Thumbnail(shot: shot)
                .frame(width: 132, height: 86)
                .onTapGesture(count: 2) { NSWorkspace.shared.open(shot.url) }
                .draggable(shot.url) {
                    Thumbnail(shot: shot).frame(width: 96, height: 64)
                }
                .help("Double-click to open, drag to move it elsewhere")
            HStack(spacing: 14) {
                Button { model.copy(shot) } label: { Image(systemName: "doc.on.doc") }
                    .help("Copy")
                Button { NSWorkspace.shared.activateFileViewerSelecting([shot.url]) } label: { Image(systemName: "folder") }
                    .help("Show in Finder")
                Button { AirDrop.share([shot.url]) } label: { Image(systemName: AirDrop.systemImage) }
                    .help("AirDrop")
                Button { model.trash(shot) } label: { Image(systemName: "trash") }
                    .help("Move to Trash")
            }
            .buttonStyle(.borderless)
            .font(.system(size: 13))
            .foregroundStyle(.white)
        }
    }
}

private struct Thumbnail: View {
    let shot: Screenshot

    var body: some View {
        Group {
            if let image = shot.thumbnail {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: shot.isVideo ? "video.fill" : "photo").foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.surface(.card))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Corner.thumbnail, style: .continuous))
        .overlay {
            if shot.isVideo {
                Image(systemName: "play.fill").font(.system(size: 10)).foregroundStyle(.white).shadow(radius: 2)
            }
        }
    }
}
