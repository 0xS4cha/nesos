import Foundation

nonisolated public struct FocusMode: Hashable, Sendable {
    public let identifier: String
    public let name: String
    public let systemImage: String
}

nonisolated public enum FocusMonitor {
    static let directory = URL(filePath: NSHomeDirectory()).appending(path: "Library/DoNotDisturb/DB")

    public static var isReadable: Bool {
        FileHandle(forReadingAtPath: directory.appending(path: "Assertions.json").path) != nil
            && (try? Data(contentsOf: directory.appending(path: "Assertions.json"))) != nil
    }

    public static func current() -> FocusMode? {
        guard let data = try? Data(contentsOf: directory.appending(path: "Assertions.json")),
              let root = try? JSONDecoder().decode(Assertions.self, from: data),
              let identifier = root.data
                  .flatMap({ $0.storeAssertionRecords ?? [] })
                  .compactMap({ $0.assertionDetails?.assertionDetailsModeIdentifier })
                  .first
        else { return nil }
        return mode(for: identifier)
    }

    public static func updates() -> AsyncStream<FocusMode?> {
        AsyncStream { continuation in
            let descriptor = open(directory.path, O_EVTONLY)
            guard descriptor >= 0 else {
                continuation.finish()
                return
            }
            continuation.yield(current())
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: [.write, .rename, .delete], queue: .global())
            source.setEventHandler { continuation.yield(current()) }
            source.setCancelHandler { close(descriptor) }
            source.resume()
            continuation.onTermination = { _ in source.cancel() }
        }
    }

    /// Every Focus set up on this Mac.
    public static func configured() -> [FocusMode] {
        guard let data = try? Data(contentsOf: directory.appending(path: "ModeConfigurations.json")),
              let json = try? JSONSerialization.jsonObject(with: data) else { return [] }
        return modes(in: json)
    }

    static func modes(in json: Any) -> [FocusMode] {
        var identifiers = Set<String>()
        func collect(_ json: Any) {
            if let dictionary = json as? [String: Any] {
                if let identifier = dictionary["modeIdentifier"] as? String, dictionary["name"] is String { identifiers.insert(identifier) }
                dictionary.values.forEach(collect)
            } else if let array = json as? [Any] {
                array.forEach(collect)
            }
        }
        collect(json)
        return identifiers
            .map { identifier in
                let (name, symbol) = known[identifier] ?? find(identifier, in: json) ?? (identifier, "moon.fill")
                return FocusMode(identifier: identifier, name: name, systemImage: symbol)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private static func mode(for identifier: String) -> FocusMode {
        let (name, symbol) = known[identifier] ?? configuredName(for: identifier) ?? (String(localized: "Focus"), "moon.fill")
        return FocusMode(identifier: identifier, name: name, systemImage: symbol)
    }

    private static let known: [String: (String, String)] = [
        "com.apple.donotdisturb.mode.default": (String(localized: "Do Not Disturb"), "moon.fill"),
        "com.apple.focus.work": (String(localized: "Work"), "briefcase.fill"),
        "com.apple.focus.personal-time": (String(localized: "Personal"), "person.fill"),
        "com.apple.focus.personal": (String(localized: "Personal"), "person.fill"),
        "com.apple.sleep.sleep-mode": (String(localized: "Sleep"), "bed.double.fill"),
        "com.apple.focus.sleep": (String(localized: "Sleep"), "bed.double.fill"),
        "com.apple.focus.reduce-interruptions": (String(localized: "Reduce Interruptions"), "moon.zzz.fill"),
        "com.apple.focus.gaming": (String(localized: "Gaming"), "gamecontroller.fill"),
        "com.apple.focus.fitness": (String(localized: "Fitness"), "figure.run"),
        "com.apple.focus.reading": (String(localized: "Reading"), "book.fill"),
        "com.apple.focus.mindfulness": (String(localized: "Mindfulness"), "apple.meditate"),
        "com.apple.donotdisturb.mode.driving": (String(localized: "Driving"), "car.fill"),
    ]

    private static func configuredName(for identifier: String) -> (String, String)? {
        guard let data = try? Data(contentsOf: directory.appending(path: "ModeConfigurations.json")),
              let json = try? JSONSerialization.jsonObject(with: data) else { return nil }
        return find(identifier, in: json)
    }

    private static func find(_ identifier: String, in json: Any) -> (String, String)? {
        if let dictionary = json as? [String: Any] {
            if dictionary["modeIdentifier"] as? String == identifier, let name = dictionary["name"] as? String {
                return (name, dictionary["symbolImageName"] as? String ?? "moon.fill")
            }
            for value in dictionary.values {
                if let found = find(identifier, in: value) { return found }
            }
        } else if let array = json as? [Any] {
            for value in array {
                if let found = find(identifier, in: value) { return found }
            }
        }
        return nil
    }

    private struct Assertions: Decodable {
        struct Entry: Decodable { let storeAssertionRecords: [Record]? }
        struct Record: Decodable { let assertionDetails: Details? }
        struct Details: Decodable { let assertionDetailsModeIdentifier: String? }
        let data: [Entry]
    }
}
