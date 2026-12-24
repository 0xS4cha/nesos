import AppKit
import NesosKit
import SwiftUI

public final class DrivesFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "drives",
        name: "External Drives",
        systemImage: "externaldrive.fill",
        summary: "When a drive or memory card is plugged in or ejected, with free space and Eject.",
        category: .files,
        tint: .gray
    )

    private let model = DrivesModel()

    public init() {}

    public func makeHomeWidget() -> AnyView? {
        AnyView(DrivesPage(model: model))
    }

    public var pageHeight: CGFloat? { model.pageHeight }

    public func run(in context: IslandContext) async {
        model.reload()
        let center = NSWorkspace.shared.notificationCenter
        let events = AsyncStream<(URL, Bool)> { continuation in
            let tokens = [
                center.addObserver(forName: NSWorkspace.didMountNotification, object: nil, queue: .main) { note in
                    if let url = note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL { continuation.yield((url, true)) }
                },
                center.addObserver(forName: NSWorkspace.didUnmountNotification, object: nil, queue: .main) { note in
                    if let url = note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL { continuation.yield((url, false)) }
                },
            ]
            nonisolated(unsafe) let observers = tokens
            continuation.onTermination = { _ in observers.forEach(center.removeObserver) }
        }
        for await (url, mounted) in events {
            let previous = model.drives
            model.reload()
            if mounted, let drive = model.drives.first(where: { $0.url == url }) {
                context.present(.mounted(drive, model: model))
            } else if !mounted, let drive = previous.first(where: { $0.url == url }) {
                context.present(.ejected(drive))
            }
        }
    }
}

struct Drive: Identifiable, Equatable {
    let url: URL
    let name: String
    let capacity: Int64
    let available: Int64
    var id: URL { url }

    var usedFraction: Double {
        capacity > 0 ? Double(capacity - available) / Double(capacity) : 0
    }
}

@MainActor
@Observable
final class DrivesModel {
    private(set) var drives: [Drive] = []
    /// The disk of the Mac, so that the page always has something to say.
    private(set) var startup: Drive?
    private(set) var ejecting: Set<URL> = []
    var error: String?

    private static let keys: Set<URLResourceKey> = [
        .volumeLocalizedNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
        .volumeIsInternalKey, .volumeIsEjectableKey, .volumeIsRemovableKey, .volumeIsBrowsableKey,
    ]

    var pageHeight: CGFloat {
        CardHeight.list(drives.count + (startup == nil ? 0 : 1) + (error == nil ? 0 : 1), rowHeight: DriveRow.height, spacing: 8, padding: 6)
    }

    /// Its free space changes all the time, unlike the list of drives.
    func reloadStartup() {
        let root = URL(filePath: "/", directoryHint: .isDirectory)
        let keys: Set<URLResourceKey> = [.volumeLocalizedNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? root.resourceValues(forKeys: keys), let capacity = values.volumeTotalCapacity else { return }
        let drive = Drive(
            url: root, name: values.volumeLocalizedName ?? "Macintosh HD", capacity: Int64(capacity),
            available: values.volumeAvailableCapacityForImportantUsage ?? 0
        )
        if drive != startup { startup = drive }
    }

    func reload() {
        reloadStartup()
        let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: Array(Self.keys),
            options: [.skipHiddenVolumes]
        ) ?? []
        drives = urls.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: Self.keys),
                  values.volumeIsBrowsable == true,
                  values.volumeIsInternal == false || values.volumeIsEjectable == true || values.volumeIsRemovable == true
            else { return nil }
            return Drive(
                url: url,
                name: values.volumeLocalizedName ?? url.lastPathComponent,
                capacity: Int64(values.volumeTotalCapacity ?? 0),
                available: Int64(values.volumeAvailableCapacity ?? 0)
            )
        }
    }

    func eject(_ drive: Drive) {
        ejecting.insert(drive.url)
        error = nil
        Task.detached { [url = drive.url] in
            let failure: String?
            do {
                try NSWorkspace.shared.unmountAndEjectDevice(at: url)
                failure = nil
            } catch {
                failure = error.localizedDescription
            }
            await MainActor.run {
                self.ejecting.remove(url)
                self.error = failure
                self.reload()
            }
        }
    }
}

private extension IslandActivity {
    static func mounted(_ drive: Drive, model: DrivesModel) -> Self {
        IslandActivity(
            key: "drive",
            priority: .critical,
            lifetime: .transient(.seconds(5)),
            accent: .orange,
            compactWidth: 110
        ) {
            Image(systemName: "externaldrive.fill").foregroundStyle(.orange)
        } trailing: {
            Text(drive.available, format: .byteCount(style: .file))
        } expanded: {
            DrivesPage(model: model)
        }
        .fitted(to: model.pageHeight)
        .peek { Text(verbatim: drive.name).truncationMode(.middle) }
        .announcing()
    }

    static func ejected(_ drive: Drive) -> Self {
        IslandActivity(key: "drive", priority: .critical, lifetime: .transient(.seconds(3)), compactWidth: 110) {
            Image(systemName: "eject.fill")
        } trailing: {
            Text("Ejected")
        }
        .peek { Text(verbatim: drive.name).truncationMode(.middle) }
        .announcing()
    }
}

private struct DrivesPage: View {
    let model: DrivesModel

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                ForEach(model.drives) { drive in
                    DriveRow(drive: drive, systemImage: "externaldrive.fill", isEjecting: model.ejecting.contains(drive.url)) {
                        model.eject(drive)
                    }
                }
                if let startup = model.startup {
                    DriveRow(drive: startup, systemImage: "internaldrive.fill", isEjecting: false, eject: nil)
                }
                if let error = model.error {
                    Text(verbatim: error).font(.caption).foregroundStyle(.red).lineLimit(2)
                }
            }
            .padding(.vertical, 6)
        }
        .scrollIndicators(.never)
        .scrollBounceBehavior(.basedOnSize)
        .onAppear(perform: model.reloadStartup)
    }
}

private struct DriveRow: View {
    static let height: CGFloat = 42

    let drive: Drive
    let systemImage: String
    let isEjecting: Bool
    let eject: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 18))
                .foregroundStyle(.orange)
                .frame(width: 40, height: 40)
                .background(.orange.opacity(0.16), in: .rect(cornerRadius: Corner.card, style: .continuous))
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(verbatim: drive.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 8)
                    Text("\(drive.available.formatted(.byteCount(style: .file))) free of \(drive.capacity.formatted(.byteCount(style: .file)))")
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(.ink(.soft))
                        .fixedSize()
                }
                LevelGauge(value: drive.usedFraction, tint: drive.usedFraction > 0.9 ? .red : .orange)
            }
            RoundButton(systemImage: "folder.fill", help: "Open in Finder") { NSWorkspace.shared.open(drive.url) }
            if let eject {
                if isEjecting {
                    ProgressView().controlSize(.small).frame(width: 30, height: 30)
                } else {
                    RoundButton(systemImage: "eject.fill", help: "Eject", action: eject)
                }
            }
        }
        .frame(height: Self.height)
    }
}
