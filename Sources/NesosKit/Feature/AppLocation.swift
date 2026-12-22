import AppKit
import os

public enum AppLocation {
    private static let logger = Logger(subsystem: "app.nesos", category: "location")

    public static var isTranslocated: Bool {
        Bundle.main.bundlePath.contains("/AppTranslocation/")
    }

    public static var isInApplications: Bool {
        Bundle.main.bundlePath.hasPrefix("/Applications/")
    }

    public static var isBundled: Bool {
        Bundle.main.bundlePath.hasSuffix(".app")
    }

    private static func originalURL() -> URL? {
        typealias Original = @convention(c) (CFURL, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Unmanaged<CFURL>?
        guard let security = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_LAZY),
              let symbol = dlsym(security, "SecTranslocateCreateOriginalPathForURL") else { return nil }
        let original = unsafeBitCast(symbol, to: Original.self)
        return original(Bundle.main.bundleURL as CFURL, nil)?.takeRetainedValue() as URL?
    }

    @MainActor
    public static func moveToApplications() throws {
        let source = isTranslocated ? (originalURL() ?? Bundle.main.bundleURL) : Bundle.main.bundleURL
        let destination = URL(filePath: "/Applications/Nesos.app")
        let files = FileManager.default
        if files.fileExists(atPath: destination.path) {
            try files.trashItem(at: destination, resultingItemURL: nil)
        }
        do {
            try files.moveItem(at: source, to: destination)
        } catch {
            try files.copyItem(at: Bundle.main.bundleURL, to: destination)
        }
        run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", destination.path])
        logger.notice("Moved to \(destination.path, privacy: .public), relaunching")
        run("/usr/bin/open", ["-n", destination.path])
        NSApplication.shared.terminate(nil)
    }

    /// Quits, and opens the app again from the same place once this copy is gone.
    @MainActor
    public static func reopen() {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = [
            "-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.1; done; exec /usr/bin/open \"$2\"",
            "sh", "\(ProcessInfo.processInfo.processIdentifier)", Bundle.main.bundlePath,
        ]
        guard (try? process.run()) != nil else { return }
        logger.notice("Reopening")
        NSApplication.shared.terminate(nil)
    }

    @discardableResult
    static func run(_ tool: String, _ arguments: [String]) -> Int32 {
        let process = Process()
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments
        guard (try? process.run()) != nil else { return -1 }
        process.waitUntilExit()
        return process.terminationStatus
    }
}

extension Permission {
    @MainActor
    public static func requestAccessibility() {
        if !AXIsProcessTrusted(), let bundleID = Bundle.main.bundleIdentifier {
            AppLocation.run("/usr/bin/tccutil", ["reset", "Accessibility", bundleID])
        }
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options) {
            openPrivacySettings("Privacy_Accessibility")
        }
    }
}
