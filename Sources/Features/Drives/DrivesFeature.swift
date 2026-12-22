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
    private(set) var ejecting: Set<URL> = []
    var error: String?

    private static let keys: Set<URLResourceKey> = [
        .volumeLocalizedNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
        .volumeIsInternalKey, .volumeIsEjectableKey, .volumeIsRemovableKey, .volumeIsBrowsableKey,
    ]

    func reload() {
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
            HStack(spacing: 6) {
                Image(systemName: "externaldrive.fill").foregroundStyle(.orange)
                Text(drive.name).truncationMode(.middle)
            }
        } trailing: {
            Text(drive.available, format: .byteCount(style: .file))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .trailing)
        } expanded: {
            DrivesPage(model: model)
        }
    }

    static func ejected(_ drive: Drive) -> Self {
        IslandActivity(key: "drive", priority: .critical, lifetime: .transient(.seconds(3)), compactWidth: 110) {
            HStack(spacing: 6) {
                Image(systemName: "eject.fill")
                Text(drive.name).truncationMode(.middle)
            }
        } trailing: {
            Text("Ejected").foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

private struct DrivesPage: View {
    let model: DrivesModel

    var body: some View {
        if model.drives.isEmpty {
            Label("No external drive", systemImage: "externaldrive")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(model.drives) { drive in
                        DriveRow(drive: drive, isEjecting: model.ejecting.contains(drive.url)) {
                            model.eject(drive)
                        }
                    }
                    if let error = model.error {
                        Text(error).font(.caption).foregroundStyle(.red)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }
            .scrollIndicators(.never)
        }
    }
}

private struct DriveRow: View {
    let drive: Drive
    let isEjecting: Bool
    let eject: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "externaldrive.fill")
                .font(.system(size: 22))
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text(drive.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                ProgressView(value: drive.usedFraction).tint(.orange)
                Text("\(drive.available.formatted(.byteCount(style: .file))) free of \(drive.capacity.formatted(.byteCount(style: .file)))")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Button {
                NSWorkspace.shared.open(drive.url)
            } label: {
                Image(systemName: "folder")
            }
            .help("Open in Finder")
            Button(action: eject) {
                if isEjecting {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "eject.fill")
                }
            }
            .disabled(isEjecting)
            .help("Eject")
        }
        .buttonStyle(.borderless)
        .font(.system(size: 15))
        .foregroundStyle(.white)
    }
}
