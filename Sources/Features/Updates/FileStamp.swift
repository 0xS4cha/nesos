import Foundation

/// Tells whether a file was replaced since it was last looked at.
nonisolated struct FileStamp: Equatable {
    private let number: Int
    private let modified: Date

    init?(_ url: URL?) {
        guard let url, let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let number = attributes[.systemFileNumber] as? Int, let modified = attributes[.modificationDate] as? Date else { return nil }
        self.number = number
        self.modified = modified
    }

    /// False when the file is gone: opening the app again would not help.
    static func isReplaced(_ url: URL?, since stamp: FileStamp?) -> Bool {
        guard let stamp, let now = FileStamp(url) else { return false }
        return now != stamp
    }
}
