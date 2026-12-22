import NesosKit
import SwiftUI

struct PriorityView: View {
    let host: FeatureHost

    @AppStorage(IslandSettings.featureOrder.key) private var storedOrder = IslandSettings.featureOrder.defaultValue

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("When several things are live, the highest in this list shows in the notch and the next one in a bubble beside it. Short alerts, such as volume or a plugged charger, always come first.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(4)
            List {
                ForEach(order, id: \.self) { id in
                    if let descriptor = host.descriptor(for: id) {
                        Label(descriptor.name, systemImage: descriptor.systemImage)
                            .foregroundStyle(host.isEnabled(id) ? .primary : .tertiary)
                    }
                }
                .onMove { source, destination in
                    var ids = order
                    ids.move(fromOffsets: source, toOffset: destination)
                    storedOrder = ids.map(\.rawValue).joined(separator: ",")
                }
            }
            .listStyle(.bordered(alternatesRowBackgrounds: true))
            HStack {
                Text("Drag to reorder.").font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer()
                Button("Reset") { storedOrder = "" }
                    .disabled(storedOrder.isEmpty)
            }
        }
        .padding(20)
    }

    private var order: [FeatureID] {
        let all = host.listed.map(\.descriptor.id)
        let saved = storedOrder.split(separator: ",").map { FeatureID(String($0)) }.filter(all.contains)
        return saved + all.filter { !saved.contains($0) }
    }
}
