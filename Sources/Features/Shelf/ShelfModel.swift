import Foundation
import NesosKit
import Observation

@Observable
final class ShelfModel {
    enum Work: Equatable {
        case zip, lighten
        case convert(FileWork.ImageFormat)
    }

    enum Outcome: Equatable {
        case made(Work, saved: Double?)
        case alreadyLight, failed
    }

    private(set) var items: [URL] = []
    /// The files something is being made of.
    private(set) var busy: Set<URL> = []
    @ObservationIgnored var didFinish: (Outcome) -> Void = { _ in }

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

    /// Makes a new file, and puts it on the shelf after those it comes from.
    func make(_ work: Work, of urls: [URL]) async {
        let urls = urls.filter { !busy.contains($0) }
        guard let last = urls.last else { return }
        busy.formUnion(urls)
        defer { busy.subtract(urls) }
        do {
            var saved: Double?
            let result: URL
            switch work {
            case .zip: result = try await FileWork.zip(urls)
            case .convert(let format): result = try await FileWork.convert(last, to: format)
            case .lighten: (result, saved) = try await FileWork.lighten(last)
            }
            items.insert(result, at: items.firstIndex(of: last).map { $0 + 1 } ?? items.count)
            save()
            didFinish(.made(work, saved: saved))
        } catch FileWork.Failure.alreadyLight {
            didFinish(.alreadyLight)
        } catch {
            didFinish(.failed)
        }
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
