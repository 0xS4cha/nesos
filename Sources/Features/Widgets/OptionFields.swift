import NesosKit
import SwiftUI

/// The options of a widget, each as the field that suits it.
struct OptionSections: View {
    let model: WidgetsModel
    let file: String

    private func value(_ option: WidgetOption) -> Binding<String> {
        Binding { model.answer(option, of: file) } set: { model.setAnswer($0, to: option, of: file) }
    }

    private func lines(_ option: WidgetOption) -> Binding<[String]> {
        let value = value(option)
        return Binding { WidgetOption.lines(value.wrappedValue) } set: { value.wrappedValue = $0.joined(separator: "\n") }
    }

    var body: some View {
        let options = model.options(of: file)
        let single = options.filter { [.text, .choice, .secret].contains($0.type) }
        if !single.isEmpty {
            Section("Settings") {
                ForEach(single) { option in
                    if option.type == .text {
                        TextField(text: value(option), prompt: Text(verbatim: option.default)) { label(option) }
                    } else if option.type == .secret {
                        SecureField(text: value(option), prompt: Text("Kept in your keychain")) { label(option) }
                    } else {
                        Picker(selection: value(option)) {
                            ForEach(option.choices ?? [], id: \.value) { Text(verbatim: $0.name).tag($0.value) }
                        } label: { label(option) }
                    }
                }
            }
        }
        ForEach(options.filter { ![.text, .choice, .secret].contains($0.type) }) { option in
            Section {
                switch option.type {
                case .dates: DatesField(lines: lines(option))
                case .zones: ZonesField(lines: lines(option))
                default: ListField(lines: lines(option), choices: option.choices ?? [])
                }
            } header: {
                Text(verbatim: option.title.text())
            } footer: {
                if let help = option.help?.text() {
                    Text(verbatim: help).font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    @ViewBuilder
    private func label(_ option: WidgetOption) -> some View {
        Text(verbatim: option.title.text())
        if let help = option.help?.text() { Text(verbatim: help) }
    }
}

/// The buttons at the end of a line.
private struct LineButtons: View {
    @Binding var lines: [String]
    let index: Int

    var body: some View {
        HStack(spacing: 10) {
            Button { lines.swapAt(index, index - 1) } label: { Image(systemName: "arrow.up") }
                .disabled(index == 0)
                .help("Move up")
            Button { lines.remove(at: index) } label: { Image(systemName: "minus.circle.fill") }
                .help("Remove")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
    }
}

private struct ListField: View {
    @Binding var lines: [String]
    let choices: [WidgetOption.Choice]

    @State private var new = ""

    var body: some View {
        ForEach(Array(lines.enumerated()), id: \.element) { index, line in
            HStack {
                Text(verbatim: choices.first { $0.value == line }?.name ?? line)
                Spacer()
                LineButtons(lines: $lines, index: index)
            }
        }
        HStack {
            TextField("Add", text: $new, prompt: Text("Add")).labelsHidden().onSubmit { add(new) }
            let left = choices.filter { !lines.contains($0.value) }
            if new.isEmpty, !left.isEmpty {
                Menu("Suggestions") {
                    ForEach(left, id: \.value) { choice in Button(choice.name) { add(choice.value) } }
                }
                .fixedSize()
            } else {
                Button("Add") { add(new) }.disabled(new.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private func add(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespaces)
        if !text.isEmpty, !lines.contains(text) { lines.append(text) }
        new = ""
    }
}

private struct DatesField: View {
    @Binding var lines: [String]

    var body: some View {
        ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
            if let day = NamedDay(line) {
                HStack {
                    TextField("Name", text: Binding { day.name } set: { set(NamedDay(day: day.day, name: $0), at: index) }, prompt: Text("Name"))
                        .labelsHidden()
                    DatePicker("Date", selection: Binding { day.day } set: { set(NamedDay(day: $0, name: day.name), at: index) }, displayedComponents: .date)
                        .labelsHidden()
                    LineButtons(lines: $lines, index: index)
                }
            }
        }
        Button("Add a Date") { lines.append(NamedDay(day: .now.addingTimeInterval(86_400 * 7), name: "").line) }
    }

    private func set(_ day: NamedDay, at index: Int) {
        guard lines.indices.contains(index) else { return }
        lines[index] = day.line
    }
}

private struct ZonesField: View {
    @Binding var lines: [String]

    @State private var search = ""

    var body: some View {
        ForEach(Array(lines.enumerated()), id: \.element) { index, zone in
            HStack {
                Text(verbatim: ZoneCity.name(of: zone))
                Spacer()
                LineButtons(lines: $lines, index: index)
            }
        }
        TextField("Add a city", text: $search, prompt: Text("Add a city")).labelsHidden()
            .onSubmit { if let first = found.first { add(first) } }
        ForEach(found) { city in
            Button { add(city) } label: {
                HStack {
                    Text(verbatim: city.name)
                    Text(verbatim: city.id).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: "plus.circle.fill").foregroundStyle(Color.accentColor)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }

    private var found: [ZoneCity] {
        search.isEmpty ? [] : Array(ZoneCity.all.lazy.filter { !lines.contains($0.id) && $0.matches(search) }.prefix(5))
    }

    private func add(_ city: ZoneCity) {
        lines.append(city.id)
        search = ""
    }
}

struct ZoneCity: Identifiable {
    let id: String
    let name: String

    /// In the user's language, such as Londres.
    static let all: [ZoneCity] = TimeZone.knownTimeZoneIdentifiers.map { ZoneCity(id: $0, name: name(of: $0)) }

    static func name(of zone: String) -> String {
        guard let timeZone = TimeZone(identifier: zone) else { return zone }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: GalleryWidget.language)
        formatter.timeZone = timeZone
        formatter.dateFormat = "VVV"
        return formatter.string(from: .now)
    }

    func matches(_ search: String) -> Bool {
        name.localizedStandardContains(search) || id.replacingOccurrences(of: "_", with: " ").localizedStandardContains(search)
    }
}
