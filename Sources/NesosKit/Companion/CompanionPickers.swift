import SwiftUI

public struct CompanionNameField: View {
    @Binding var name: String

    public init(name: Binding<String>) { _name = name }

    public var body: some View {
        TextField(text: $name, prompt: Text(verbatim: CompanionSettings.defaultName)) { Text("Name") }
            .onChange(of: name) { _, new in if new.count > 16 { name = String(new.prefix(16)) } }
    }
}

public struct CompanionColorPicker: View {
    /// The raw value of a `CompanionColor`.
    @Binding var selection: String

    public init(selection: Binding<String>) { _selection = selection }

    public var body: some View {
        HStack(spacing: 8) {
            ForEach(CompanionColor.allCases, id: \.self) { swatch($0) }
        }
    }

    private func swatch(_ option: CompanionColor) -> some View {
        Button { selection = option.rawValue } label: {
            Circle()
                .fill(option.color)
                .strokeBorder(.white.opacity(0.25), lineWidth: 1)
                .frame(width: 20, height: 20)
                .padding(3)
                .overlay { if selection == option.rawValue { Circle().strokeBorder(.tint, lineWidth: 2) } }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label(option)))
        .accessibilityAddTraits(selection == option.rawValue ? .isSelected : [])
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
