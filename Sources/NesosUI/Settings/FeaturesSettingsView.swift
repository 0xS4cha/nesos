import NesosKit
import SwiftUI

struct FeaturesSettingsView: View {
    let host: FeatureHost

    var body: some View {
        Form {
            ForEach(host.features, id: \.descriptor.id) { feature in
                let descriptor = feature.descriptor
                Section {
                    Toggle(isOn: binding(for: descriptor.id)) {
                        Label {
                            Text(descriptor.name)
                            if !descriptor.summary.isEmpty {
                                Text(descriptor.summary)
                            }
                        } icon: {
                            Image(systemName: descriptor.systemImage)
                        }
                    }
                    if host.isEnabled(descriptor.id), let settings = feature.makeSettingsView() {
                        settings
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func binding(for id: FeatureID) -> Binding<Bool> {
        Binding {
            host.isEnabled(id)
        } set: {
            host.setEnabled(id, $0)
        }
    }
}
