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
            // From "serious" on, macOS itself slows the Mac down.
            if ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue { companion.react(.hot) }
            try? await Task.sleep(for: .seconds(2))
        }
        companion.rest()
    }

    public var settingsTexts: [LocalizedStringResource] {
        ["Let it live in the island", "Where it shows", "Side", "Show its name when it says hello", "Sit on the progress bar of the player", "Take the colour of the moment"]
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
    @State private var gesture: CompanionGesture?

    private struct Scene: Identifiable {
        let mood: () -> CompanionMood
        let title: LocalizedStringKey
        let systemImage: String
        var id: String { systemImage }
    }

    private static let scenes = [
        Scene(mood: { .hello }, title: "Hello", systemImage: "hand.wave.fill"),
        Scene(mood: { .curious }, title: "Curious", systemImage: "eyes"),
        Scene(mood: { .listening }, title: "Music", systemImage: "headphones"),
        Scene(mood: { .watching(until: .now.addingTimeInterval(45)) }, title: "Timer", systemImage: "timer"),
        Scene(mood: { .startled }, title: "Time's up", systemImage: "bell.fill"),
        Scene(mood: { .typing }, title: "Claude works", systemImage: "laptopcomputer"),
        Scene(mood: { .asking }, title: "Needs you", systemImage: "questionmark"),
        Scene(mood: { .cheering }, title: "Good news", systemImage: "party.popper.fill"),
        Scene(mood: { .hiding }, title: "Failed", systemImage: "eye.fill"),
        Scene(mood: { .eating }, title: "Files", systemImage: "doc.fill"),
        Scene(mood: { .calling }, title: "On a call", systemImage: "phone.fill"),
        Scene(mood: { .hungry }, title: "Low Battery", systemImage: "battery.25percent"),
        Scene(mood: { .hot }, title: "The Mac is hot", systemImage: "thermometer.high"),
        Scene(mood: { .sleeping }, title: "Late at night", systemImage: "moon.zzz.fill"),
    ]

    var body: some View {
        let isOn = host.isEnabled(feature)
        VStack(spacing: 0) {
            stage.padding(.horizontal, 28).padding(.top, 14)
            Form {
                Section {
                    Toggle("Let it live in the island", isOn: Binding { isOn } set: { host.setEnabled(feature, $0) }).findable("Let it live in the island")
                    if isOn {
                        LabeledContent("See it in the island") { Button("Say Hello", action: sayHello) }
                    }
                    Picker("Where it shows", selection: $place) {
                        Text("In the island").tag(CompanionPlace.island.rawValue)
                        Text("Under the notch").tag(CompanionPlace.below.rawValue)
                        Text("Only its eyes").tag(CompanionPlace.eyes.rawValue)
                    }
                    .findable("Where it shows")
                    if place == CompanionPlace.island.rawValue {
                        Picker("Side", selection: $side) {
                            Text("Left of the notch").tag(CompanionSide.left.rawValue)
                            Text("Right of the notch").tag(CompanionSide.right.rawValue)
                        }
                        .findable("Side")
                    }
                } footer: {
                    Text("It comes out for a few seconds, then goes back in. It hides while your screen is locked, recorded or shared.")
                        .font(.caption).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Section {
                    CompanionNameField(name: $name)
                    Toggle("Show its name when it says hello", isOn: $showsName).findable("Show its name when it says hello")
                    LabeledContent("Colour") { CompanionColorPicker(selection: $color) }
                    Toggle("Sit on the progress bar of the player", isOn: $sits).findable("Sit on the progress bar of the player")
                    Toggle(isOn: $followsActivity) {
                        Text("Take the colour of the moment")
                        Text("The artwork while music plays, green or red after a build.")
                    }
                    .findable("Take the colour of the moment")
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
                    CompanionInside(mood: mood, since: since, gesture: gesture, paint: paint, name: name, height: 58)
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
                    mood: mood, since: since, gesture: gesture, paint: paint, name: name, showsName: showsName, scale: 1.9,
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
                            let next = scene.mood()
                            gesture = .next(for: next, after: next.isSameKind(as: mood) ? gesture : nil)
                            mood = next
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
        .clipShape(.rect(cornerRadius: Corner.card, style: .continuous))
    }
}
