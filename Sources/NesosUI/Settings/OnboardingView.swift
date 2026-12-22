import NesosKit
import SwiftUI

public struct OnboardingView: View {
    public static let revision = 2

    let host: FeatureHost
    let finish: () -> Void
    @State private var step = ProcessInfo.processInfo.environment["NESOS_WELCOME"].flatMap { Int($0) } ?? 0

    public init(host: FeatureHost, finish: @escaping () -> Void) {
        self.host = host
        self.finish = finish
    }

    private let steps: [LocalizedStringKey] = ["Welcome", "Look", "Companion", "Features", "Permissions", "Done"]

    public var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case 0: WelcomeStep()
                case 1: LookStep()
                case 2: CompanionStep(host: host)
                case 3: FeaturesStep(host: host)
                case 4: PermissionsStep(host: host)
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
            Logo()
                .padding(.top, 16)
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

private struct CompanionStep: View {
    let host: FeatureHost

    @AppStorage(CompanionSettings.name.key) private var name = CompanionSettings.name.defaultValue
    @AppStorage(CompanionSettings.color.key) private var color = CompanionSettings.color.defaultValue
    @AppStorage(CompanionSettings.place.key) private var place = CompanionSettings.place.defaultValue
    @State private var since = Date.now

    private static let feature: FeatureID = "companion"

    var body: some View {
        let isOn = host.isEnabled(Self.feature)
        VStack(spacing: 18) {
            StepHeader(title: "Companion", subtitle: "A little blob that lives in the island and comes out when something happens.")
            HStack(spacing: 14) {
                choice("With a companion", isSelected: isOn) { preview(isOn: true) } action: { set(true) }
                choice("Without", isSelected: !isOn) { preview(isOn: false) } action: { set(false) }
            }
            Form {
                CompanionNameField(name: $name)
                LabeledContent("Colour") { CompanionColorPicker(selection: $color) }
                Picker("Where it shows", selection: $place) {
                    Text("In the island").tag(CompanionPlace.island.rawValue)
                    Text("Under the notch").tag(CompanionPlace.below.rawValue)
                    Text("Only its eyes").tag(CompanionPlace.eyes.rawValue)
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .frame(height: 160)
            .disabled(!isOn)
            .opacity(isOn ? 1 : 0.4)
            Text("Its shape comes from its name.").font(.caption).foregroundStyle(.secondary).opacity(isOn ? 1 : 0)
            Spacer(minLength: 0)
        }
        .animation(.snappy, value: isOn)
    }

    private func set(_ isOn: Bool) {
        guard host.isEnabled(Self.feature) != isOn else { return }
        since = .now
        host.setEnabled(Self.feature, isOn)
    }

    private func choice(
        _ title: LocalizedStringKey, isSelected: Bool, @ViewBuilder preview: () -> some View, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                preview()
                    .frame(width: 236, height: 120, alignment: .top)
                    .background(LinearGradient(
                        colors: [Color(red: 0.42, green: 0.55, blue: 0.86), Color(red: 0.78, green: 0.62, blue: 0.82)],
                        startPoint: .top, endPoint: .bottom
                    ))
                    .clipShape(.rect(cornerRadius: 12, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 3)
                    }
                Text(title).font(.callout.weight(isSelected ? .semibold : .regular))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func preview(isOn: Bool) -> some View {
        let paint = (CompanionColor(rawValue: color) ?? .violet).paint
        let island = UnevenRoundedRectangle(bottomLeadingRadius: 14, bottomTrailingRadius: 14, style: .continuous)
        if isOn, place == CompanionPlace.island.rawValue {
            CompanionInside(mood: .hello, since: since, paint: paint, name: name, height: 50)
                .frame(width: 62)
                .frame(width: 190, height: 50, alignment: .leading)
                .background(.black, in: island)
                .clipShape(island)
        } else {
            VStack(spacing: 0) {
                island.fill(.black).frame(width: isOn ? 150 : 130, height: 28).zIndex(1)
                if isOn {
                    CompanionFigure(
                        mood: .hello, since: since, paint: paint, name: name, showsName: false, scale: 1.4,
                        onlyEyes: place == CompanionPlace.eyes.rawValue
                    )
                    .padding(.top, -CompanionFigure.overlap * 1.4)
                }
            }
        }
    }
}

private struct FeaturesStep: View {
    let host: FeatureHost

    var body: some View {
        VStack(spacing: 14) {
            StepHeader(title: "Features", subtitle: "Keep what you want in the notch. Each has more options in Settings › Features.")
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(host.listed, id: \.descriptor.id) { feature in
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
            Logo().padding(.top, 40)
            Text("You're all set").font(.largeTitle.bold())
            Text("Move the pointer to the notch to try it. Settings are in the menu bar, under the Nesos icon.")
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

private struct Logo: View {
    var body: some View {
        Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(width: 104, height: 104)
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

