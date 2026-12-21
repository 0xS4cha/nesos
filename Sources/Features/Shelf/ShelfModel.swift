import Foundation
import NesosKit
import Observation

@Observable
final class ShelfModel {
    private(set) var items: [URL] = []

    @ObservationIgnored private let storage = Setting.feature("shelf", "items", default: [String]())

    init() {
        items = storage.value
            .map { URL(filePath: $0) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    func add(_ urls: [URL]) {
        let new = urls.filter { !items.contains($0) }
        items.append(contentsOf: new)
        save()
    }

    func remove(_ url: URL) {
        items.removeAll { $0 == url }
        save()
    }

    func clear() {
        items.removeAll()
        save()
    }

    private func save() {
        storage.value = items.map(\.path)
    }
}
