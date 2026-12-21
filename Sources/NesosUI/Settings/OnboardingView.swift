import NesosKit
import SwiftUI

public struct OnboardingView: View {
    public static let revision = 2

    let host: FeatureHost
    let finish: () -> Void
    @State private var step = 0

    public init(host: FeatureHost, finish: @escaping () -> Void) {
        self.host = host
        self.finish = finish
    }

    private let steps: [LocalizedStringKey] = ["Welcome", "Look", "Features", "Permissions", "Done"]

    public var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case 0: WelcomeStep()
                case 1: LookStep()
                case 2: FeaturesStep(host: host)
                case 3: PermissionsStep(host: host)
                default: DoneStep()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .id(step)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            Divider()
            HStack {
                Button("Back") { go(to: step - 1) }
                    .opacity(step == 0 ? 0 : 1)
                    .disabled(step == 0)
                Spacer()
                HStack(spacing: 6) {
                    ForEach(steps.indices, id: \.self) { index in
                        Capsule()
                            .fill(index == step ? Color.accentColor : Color.secondary.opacity(0.3))
                            .frame(width: index == step ? 16 : 6, height: 6)
                    }
                }
                Spacer()
                Button(step == steps.count - 1 ? "Start" : "Continue") {
                    if step == steps.count - 1 { finish() } else { go(to: step + 1) }
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: 560, height: 560)
    }

    private func go(to index: Int) {
        withAnimation(.snappy) { step = min(max(index, 0), steps.count - 1) }
    }
}

private struct StepHeader: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey

    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.title.bold())
            Text(subtitle).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(.top, 28)
        .padding(.horizontal, 32)
    }
}

private struct WelcomeStep: View {
    var body: some View {
        VStack(spacing: 22) {
            IslandIllustration()
                .padding(.top, 36)
            Text("Welcome to Nesos").font(.largeTitle.bold())
            Text("A live island in your notch. A few steps to set it up.")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 14) {
                Tip(symbol: "cursorarrow.rays", text: "Hover the notch to open the island.")
                Tip(symbol: "hand.draw", text: "Swipe up on it with two fingers to hide an activity, down to bring it back.")
                Tip(symbol: "rectangle.on.rectangle", text: "Swipe sideways or click the dots to change page.")
                Tip(symbol: "doc.on.doc", text: "Drag files onto the notch to keep them on the shelf or AirDrop them.")
            }
            .frame(maxWidth: 400, alignment: .leading)
            Spacer()
        }
    }
}

private struct LookStep: View {
    @AppStorage(IslandSettings.look.key) private var look = IslandSettings.look.defaultValue
    @AppStorage(IslandSettings.style.key) private var style = IslandSettings.style.defaultValue
    @AppStorage(IslandSettings.opensOnHover.key) private var opensOnHover = IslandSettings.opensOnHover.defaultValue

    var body: some View {
        VStack(spacing: 22) {
            StepHeader(title: "Look", subtitle: "You can change all of this later in Settings › Appearance.")
            HStack(spacing: 14) {
                LookCard(title: "Minimal black", value: IslandLook.minimal.rawValue, selection: $look) {
                    Capsule().fill(.black)
                }
                LookCard(title: "Glass", value: IslandLook.glass.rawValue, selection: $look) {
                    Capsule().fill(.ultraThinMaterial).overlay(Capsule().strokeBorder(.white.opacity(0.3)))
                }
                LookCard(title: "Classic", value: IslandLook.classic.rawValue, selection: $look) {
                    Capsule().fill(.black).overlay(Capsule().strokeBorder(.pink, lineWidth: 2))
                }
            }
            Form {
                Picker("Style", selection: $style) {
                    Text("Automatic").tag(IslandStyle.automatic.rawValue)
                    Text("Attached to the notch").tag(IslandStyle.notch.rawValue)
                    Text("Floating island").tag(IslandStyle.floating.rawValue)
                }
                Picker("Open the island", selection: $opensOnHover) {
                    Text("On hover").tag(true)
                    Text("On click").tag(false)
                }
                .pickerStyle(.segmented)
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .frame(height: 130)
            Spacer()
        }
    }
}

private struct LookCard<Preview: View>: View {
    let title: LocalizedStringKey
    let value: String
    @Binding var selection: String
    @ViewBuilder let preview: Preview

    var body: some View {
        Button { selection = value } label: {
            VStack(spacing: 10) {
                ZStack {
                    LinearGradient(colors: [.indigo.opacity(0.6), .pink.opacity(0.4)], startPoint: .top, endPoint: .bottom)
                    preview.frame(width: 96, height: 28)
                }
                .frame(width: 140, height: 80)
                .clipShape(.rect(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(selection == value ? Color.accentColor : .clear, lineWidth: 3)
                )
                Text(title).font(.callout.weight(selection == value ? .semibold : .regular))
            }
        }
        .buttonStyle(.plain)
    }
}

private struct FeaturesStep: View {
    let host: FeatureHost

    var body: some View {
        VStack(spacing: 14) {
            StepHeader(title: "Features", subtitle: "Keep what you want in the notch. Each has more options in Settings › Features.")
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(host.features, id: \.descriptor.id) { feature in
                        let descriptor = feature.descriptor
                        Toggle(isOn: Binding {
                            host.isEnabled(descriptor.id)
                        } set: {
                            host.setEnabled(descriptor.id, $0)
                        }) {
                            Label(descriptor.name, systemImage: descriptor.systemImage)
                                .lineLimit(1)
                        }
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
                    }
                }
                .padding(.horizontal, 28)
            }
        }
    }
}

private struct PermissionsStep: View {
    let host: FeatureHost

    var body: some View {
        VStack(spacing: 4) {
            StepHeader(title: "Permissions", subtitle: "Allow what you want now. All are optional: a feature without its permission stays quiet.")
            if AppLocation.isBundled, !AppLocation.isInApplications {
                MoveToApplicationsBanner()
                    .padding(.horizontal, 28)
                    .padding(.top, 12)
            }
            PermissionsView(host: host)
        }
    }
}

private struct DoneStep: View {
    var body: some View {
        VStack(spacing: 18) {
            IslandIllustration().padding(.top, 60)
            Text("You're all set").font(.largeTitle.bold())
            Text("Move the pointer to the notch to try it. Settings are in the menu bar, under the capsule icon.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
            Spacer()
        }
    }
}

struct MoveToApplicationsBanner: View {
    @State private var error: String?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow).font(.title2)
            VStack(alignment: .leading, spacing: 2) {
                Text("Move Nesos to Applications").font(.headline)
                Text(error ?? String(localized: "macOS doesn't keep permissions for an app opened from Downloads."))
                    .font(.caption)
                    .foregroundStyle(error == nil ? Color.secondary : .red)
            }
            Spacer()
            Button("Move and Relaunch") {
                do {
                    try AppLocation.moveToApplications()
                } catch {
                    self.error = error.localizedDescription
                }
            }
        }
        .padding(12)
        .background(.yellow.opacity(0.12), in: .rect(cornerRadius: 10))
    }
}

private struct IslandIllustration: View {
    var body: some View {
        Capsule()
            .fill(.black)
            .frame(width: 160, height: 42)
            .overlay {
                HStack {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(LinearGradient(colors: [.pink, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 24, height: 24)
                    Spacer()
                    Image(systemName: "waveform").foregroundStyle(.pink)
                }
                .padding(.horizontal, 12)
            }
            .shadow(color: .pink.opacity(0.35), radius: 14, y: 6)
    }
}

private struct Tip: View {
    let symbol: String
    let text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(.tint).frame(width: 26)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}

