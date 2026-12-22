import Foundation

nonisolated enum CommandInstaller {
    static var bundledCommand: URL {
        Bundle.main.bundleURL.appending(path: "Contents/Helpers/nesos")
    }

    static var candidates: [URL] {
        ["/opt/homebrew/bin", "/usr/local/bin"].map { URL(filePath: $0) }
            + [URL.homeDirectory.appending(path: ".local/bin")]
    }

    static func installedLink(command: URL = bundledCommand, folders: [URL] = candidates) -> URL? {
        folders.map { $0.appending(path: "nesos") }.first { link in
            (try? FileManager.default.destinationOfSymbolicLink(atPath: link.path)) == command.path
        }
    }

    static func install(command: URL = bundledCommand, folders: [URL] = candidates) throws -> URL {
        let files = FileManager.default
        guard files.isExecutableFile(atPath: command.path) else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: command.path])
        }
        guard let folder = folders.first(where: { files.isWritableFile(atPath: $0.path) }) ?? folders.last else {
            throw CocoaError(.fileWriteNoPermission)
        }
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let link = folder.appending(path: "nesos")
        if let target = try? files.destinationOfSymbolicLink(atPath: link.path) {
            guard target.hasSuffix("/Contents/Helpers/nesos") else {
                throw CocoaError(.fileWriteFileExists, userInfo: [NSFilePathErrorKey: link.path])
            }
            try files.removeItem(at: link)
        }
        try files.createSymbolicLink(at: link, withDestinationURL: command)
        return link
    }
}
