import Foundation

nonisolated enum MusicLibrary {
    static let bundleID = "com.apple.Music"

    static func isFavorite() async -> Bool? {
        let result = await run("""
            tell application "Music"
                try
                    return favorited of current track as string
                on error
                    return loved of current track as string
                end try
            end tell
            """)
        return result.map { $0 == "true" }
    }

    static func setFavorite(_ favorite: Bool) async -> Bool {
        await run("""
            tell application "Music"
                try
                    set favorited of current track to \(favorite)
                on error
                    set loved of current track to \(favorite)
                end try
            end tell
            """) != nil
    }

    static func playlists() async -> [String] {
        let result = await run("""
            tell application "Music"
                set out to ""
                repeat with p in (every user playlist whose smart is false and special kind is none)
                    set out to out & name of p & linefeed
                end repeat
                return out
            end tell
            """)
        return result?.split(separator: "\n").map(String.init) ?? []
    }

    static func add(toPlaylist name: String) async -> Bool {
        let escaped = name.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        return await run("""
            tell application "Music"
                set t to current track
                try
                    duplicate t to playlist "\(escaped)"
                on error
                    set t to (duplicate t to source "Library")
                    duplicate t to playlist "\(escaped)"
                end try
            end tell
            """) != nil
    }

    private static func run(_ script: String) async -> String? {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(filePath: "/usr/bin/osascript")
            process.arguments = ["-e", script]
            let output = Pipe()
            process.standardOutput = output
            process.standardError = Pipe()
            process.terminationHandler = { process in
                let data = output.fileHandleForReading.readDataToEndOfFile()
                let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                continuation.resume(returning: process.terminationStatus == 0 ? text : nil)
            }
            do {
                try process.run()
            } catch {
                continuation.resume(returning: nil)
            }
        }
    }
}
