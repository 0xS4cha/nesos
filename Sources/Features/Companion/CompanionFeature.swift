import NesosKit
import NesosSystem
import SwiftUI

public final class CompanionFeature: IslandFeature {
    public let descriptor = FeatureDescriptor(
        id: "companion",
        name: "Companion",
        systemImage: "face.smiling.inverse",
        summary: "A little blob that lives in the island and comes out when something happens.",
        category: .other,
        tint: .purple
    )

    static let hasSaidHello = Setting.feature("companion", "hasSaidHello", default: false)

    private var companion: Companion?

    public init() {}

    public func run(in context: IslandContext) async {
        let companion = context.companion
        self.companion = companion
        companion.wake { ScreenLock.isLocked || ScreenWatch.isWatched == true }
        if !Self.hasSaidHello.value, companion.react(.hello) { Self.hasSaidHello.value = true }
        while !Task.isCancelled {
            companion.check()
            try? await Task.sleep(for: .seconds(2))
        }
        companion.rest()
    }

    public func makeHub(host: FeatureHost) -> AnyView? {
        AnyView(CompanionHub(host: host, feature: descriptor.id) { [weak self] in self?.companion?.react(.hello) })
    }
}

private struct CompanionHub: View {
    let host: FeatureHost
    let feature: FeatureID
    let sayHello: () -> Void

    @AppStorage(CompanionSettings.name.key) private var name = CompanionSettings.name.defaultValue
    @AppStorage(CompanionSettings.place.key) private var place = CompanionSettings.place.defaultValue
    @AppStorage(CompanionSettings.side.key) private var side = CompanionSettings.side.defaultValue
    @AppStorage(CompanionSettings.sits.key) private var sits = CompanionSettings.sits.defaultValue
    @AppStorage(CompanionSettings.showsName.key) private var showsName = CompanionSettings.showsName.defaultValue
    @AppStorage(CompanionSettings.followsActivity.key) private var followsActivity = CompanionSettings.followsActivity.defaultValue
    @AppStorage(CompanionSettings.color.key) private var color = CompanionSettings.color.defaultValue
    @State private var mood = CompanionMood.hello
    @State private var since = Date.now

    private struct Scene: Identifiable {
        let mood: () -> CompanionMood
        let title: LocalizedStringKey
        let systemImage: String
        var id: String { systemImage }
    }

    private static let scenes = [
        Scene(mood: { .hello }, title: "Hello", systemImage: "hand.wave.fill"),
        Scene(mood: { .listening }, title: "Music", systemImage: "headphones"),
        Scene(mood: { .watching(until: .now.addingTimeInterval(45)) }, title: "Timer", systemImage: "timer"),
        Scene(mood: { .startled }, title: "Time's up", systemImage: "bell.fill"),
        Scene(mood: { .typing }, title: "Claude works", systemImage: "laptopcomputer"),
        Scene(mood: { .asking }, title: "Needs you", systemImage: "questionmark"),
        Scene(mood: { .cheering }, title: "Good news", systemImage: "party.popper.fill"),
        Scene(mood: { .hiding }, title: "Failed", systemImage: "eye.fill"),
        Scene(mood: { .eating }, title: "Files", systemImage: "doc.fill"),
        Scene(mood: { .sleeping }, title: "Late at night", systemImage: "moon.zzz.fill"),
    ]

    var body: some View {
        let isOn = host.isEnabled(feature)
        VStack(spacing: 0) {
            stage.padding(.horizontal, 28).padding(.top, 14)
            Form {
                Section {
                    Toggle("Let it live in the island", isOn: Binding { isOn } set: { host.setEnabled(feature, $0) })
                    if isOn {
                        LabeledContent("See it in the island") { Button("Say Hello", action: sayHello) }
                    }
                    Picker("Where it shows", selection: $place) {
                        Text("In the island").tag(CompanionPlace.island.rawValue)
                        Text("Under the notch").tag(CompanionPlace.below.rawValue)
                        Text("Only its eyes").tag(CompanionPlace.eyes.rawValue)
                    }
                    if place == CompanionPlace.island.rawValue {
                        Picker("Side", selection: $side) {
                            Text("Left of the notch").tag(CompanionSide.left.rawValue)
                            Text("Right of the notch").tag(CompanionSide.right.rawValue)
                        }
                    }
                } footer: {
                    Text("It comes out for a few seconds, then goes back in. It hides while your screen is locked, recorded or shared.")
                        .font(.caption).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Section {
                    TextField(text: $name, prompt: Text(verbatim: CompanionSettings.defaultName)) { Text("Name") }
                        .onChange(of: name) { _, new in if new.count > 16 { name = String(new.prefix(16)) } }
                    Toggle("Show its name when it says hello", isOn: $showsName)
                    LabeledContent("Colour") {
                        HStack(spacing: 8) {
                            ForEach(CompanionColor.allCases, id: \.self) { swatch($0) }
                        }
                    }
                    Toggle("Sit on the progress bar of the player", isOn: $sits)
                    Toggle(isOn: $followsActivity) {
                        Text("Take the colour of the moment")
                        Text("The artwork while music plays, green or red after a build.")
                    }
                } footer: {
                    Text("Its shape comes from its name.")
                        .font(.caption).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Section {
                    Text("Rest the pointer just under the notch to make it look out, and stroke it to please it.")
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
        }
    }

    private var paint: CompanionPaint { (CompanionColor(rawValue: color) ?? .violet).paint }

    private var stage: some View {
        VStack(spacing: 0) {
            if place == CompanionPlace.island.rawValue {
                HStack(spacing: 0) {
                    if side == CompanionSide.right.rawValue { Spacer(minLength: 0) }
                    CompanionInside(mood: mood, since: since, paint: paint, name: name, height: 58)
                        .frame(width: 70)
                    if side == CompanionSide.left.rawValue { Spacer(minLength: 0) }
                }
                .frame(width: 280, height: 58)
                .background(.black, in: UnevenRoundedRectangle(bottomLeadingRadius: 20, bottomTrailingRadius: 20, style: .continuous))
                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 20, bottomTrailingRadius: 20, style: .continuous))
                .frame(height: 30 + (CompanionFigure.size.height - CompanionFigure.overlap) * 1.9, alignment: .top)
            } else {
                UnevenRoundedRectangle(bottomLeadingRadius: 14, bottomTrailingRadius: 14, style: .continuous)
                    .fill(.black)
                    .frame(width: 210, height: 30)
                    .zIndex(1)
                CompanionFigure(
                    mood: mood, since: since, paint: paint, name: name, showsName: showsName, scale: 1.9,
                    onlyEyes: place == CompanionPlace.eyes.rawValue
                )
                .id("\(since) \(place)")
                .transition(.asymmetric(insertion: .companion, removal: .identity))
                .padding(.top, -CompanionFigure.overlap * 1.9)
                .animation(.spring(response: 0.62, dampingFraction: 0.68), value: since)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(Self.scenes) { scene in
                        let isSelected = scene.mood().isSameKind(as: mood)
                        Button {
                            mood = scene.mood()
                            since = .now
                        } label: {
                            Label(scene.title, systemImage: scene.systemImage)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(isSelected ? .black : .white)
                                .padding(.horizontal, 10)
                                .frame(height: 24)
                                .background(isSelected ? .white : .black.opacity(0.35), in: .capsule)
                                .contentShape(.capsule)
                        }
                        .buttonStyle(PressStyle())
                    }
                }
                .padding(.horizontal, 12)
            }
            .scrollIndicators(.never)
            .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity)
        .background(LinearGradient(colors: [Color(red: 0.42, green: 0.55, blue: 0.86), Color(red: 0.78, green: 0.62, blue: 0.82)], startPoint: .top, endPoint: .bottom))
        .clipShape(.rect(cornerRadius: 14, style: .continuous))
    }

    private func swatch(_ option: CompanionColor) -> some View {
        Button { color = option.rawValue } label: {
            Circle()
                .fill(option.color)
                .strokeBorder(.white.opacity(0.25), lineWidth: 1)
                .frame(width: 20, height: 20)
                .padding(3)
                .overlay { if color == option.rawValue { Circle().strokeBorder(.tint, lineWidth: 2) } }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label(option)))
        .accessibilityAddTraits(color == option.rawValue ? .isSelected : [])
        .help(Text(label(option)))
    }

    private func label(_ option: CompanionColor) -> LocalizedStringKey {
        switch option {
        case .black: "Black"
        case .blue: "Blue"
        case .violet: "Violet"
        case .pink: "Pink"
        case .orange: "Orange"
        case .green: "Green"
        }
    }
}
