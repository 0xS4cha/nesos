import Foundation

/// macOS copies what an app downloads to its cache folder, addresses included. Those of the
/// lyrics hold the title and artist of every track, so Nesos keeps no answer. What it needs
/// again, it remembers itself: a cache in memory only grew by several megabytes.
public enum WebCache {
    /// Call it before the first request.
    public static func turnOff() {
        if let id = Bundle.main.bundleIdentifier {
            erase(in: .cachesDirectory.appending(path: id))
        }
        URLCache.shared = URLCache(memoryCapacity: 0, diskCapacity: 0)
    }

    /// Removes the copies of earlier versions. The folder also holds the downloads of Sparkle, which stay.
    static func erase(in folder: URL) {
        for name in ["Cache.db", "Cache.db-shm", "Cache.db-wal", "fsCachedData"] {
            try? FileManager.default.removeItem(at: folder.appending(path: name))
        }
    }
}
