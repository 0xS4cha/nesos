import NesosKit
import SwiftUI

struct PagesView: View {
    let host: FeatureHost

    @AppStorage(IslandSettings.pageOrder.key) private var order = IslandSettings.pageOrder.defaultValue
    @AppStorage(IslandSettings.hiddenPages.key) private var hidden = IslandSettings.hiddenPages.defaultValue

    private var arrangement: PageArrangement { PageArrangement(pages: order, hidden: hidden) }

    var body: some View {
        let pages = Dictionary(host.pages().map { ($0.id, $0) }) { first, _ in first }
        let ids = arrangement.sorted(host.pages().map(\.id))
        VStack(alignment: .leading, spacing: 10) {
            Text("Only features that are on have a page. What is live, such as a call or a timer, always comes first. The blocks of At a Glance are chosen in the island, with its pencil.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(4)
            List {
                ForEach(ids, id: \.self) { id in
                    if let page = pages[id] {
                        let isShown = !arrangement.hidden.contains(id)
                        HStack {
                            Label { Text(verbatim: page.title) } icon: { Image(systemName: page.systemImage) }
                                .foregroundStyle(isShown ? .primary : .tertiary)
                            Spacer()
                            Toggle("Show this page", isOn: Binding { isShown } set: { show(id, $0) })
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.mini)
                        }
                    }
                }
                .onMove { source, destination in
                    var moved = ids
                    moved.move(fromOffsets: source, toOffset: destination)
                    // Pages of features that are off keep their place for later.
                    order = PageArrangement.text(moved + arrangement.order.filter { !moved.contains($0) })
                }
            }
            .listStyle(.bordered(alternatesRowBackgrounds: true))
            HStack {
                Text("Drag to reorder.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Reset") {
                    order = ""
                    hidden = ""
                }
                .disabled(order.isEmpty && hidden.isEmpty)
            }
        }
        .padding(20)
    }

    private func show(_ id: FeatureID, _ isShown: Bool) {
        var ids = arrangement.hidden
        if isShown { ids.remove(id) } else { ids.insert(id) }
        hidden = PageArrangement.text(ids.sorted { $0.rawValue < $1.rawValue })
    }
}
