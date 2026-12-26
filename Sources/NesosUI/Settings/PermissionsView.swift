import NesosKit
import SwiftUI

public struct PermissionsView: View {
    let host: FeatureHost
    @State private var tick = 0

    public init(host: FeatureHost) {
        self.host = host
    }

    public var body: some View {
        Form {
            if AppLocation.isBundled, !AppLocation.isInApplications {
                Section { MoveToApplicationsBanner() }
            }
            Section {
                if host.permissions.isEmpty {
                    Text("The enabled features need no permission.").foregroundStyle(.secondary)
                }
                ForEach(host.permissions) { permission in
                    PermissionRow(permission: permission, isGranted: permission.isGranted())
                        .id("\(permission.id)-\(tick)")
                        .findable(name: String(localized: permission.title))
                }
            } footer: {
                Text("All are optional: a feature without its permission simply stays quiet.")
                    .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                tick += 1
            }
        }
    }
}

struct PermissionRow: View {
    let permission: Permission
    let isGranted: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: permission.systemImage)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(permission.title).font(.headline)
                Text(permission.reason).font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer()
            if isGranted {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.title3)
            } else {
                Button("Allow") { permission.request() }
            }
        }
        .padding(.vertical, 2)
    }
}
