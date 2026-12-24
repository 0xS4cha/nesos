import Foundation
import Testing
@testable import NesosKit

struct WebCacheTests {
    @Test func erasesAnswersAndKeepsTheRest() throws {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appending(path: "nesos-cache-\(UUID().uuidString)")
        defer { try? files.removeItem(at: folder) }
        for name in ["fsCachedData", "org.sparkle-project.Sparkle"] {
            try files.createDirectory(at: folder.appending(path: name), withIntermediateDirectories: true)
            try Data("a".utf8).write(to: folder.appending(path: "\(name)/file"))
        }
        for name in ["Cache.db", "Cache.db-shm", "Cache.db-wal"] { try Data("a".utf8).write(to: folder.appending(path: name)) }

        WebCache.erase(in: folder)
        #expect(try files.contentsOfDirectory(atPath: folder.path) == ["org.sparkle-project.Sparkle"])
        #expect(files.fileExists(atPath: folder.appending(path: "org.sparkle-project.Sparkle/file").path))

        WebCache.erase(in: folder.appending(path: "missing"))
    }

    @Test func keepsNoAnswer() throws {
        let before = URLCache.shared
        defer { URLCache.shared = before }
        WebCache.turnOff()
        #expect(URLCache.shared.memoryCapacity == 0)
        #expect(URLCache.shared.diskCapacity == 0)
    }
}
