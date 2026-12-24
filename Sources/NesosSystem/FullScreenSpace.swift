import ColorSync
import CoreGraphics
import Darwin
import Foundation

/// Tells whether a display shows a full-screen app, split view included.
public enum FullScreenSpace {
    private typealias MainConnection = @convention(c) () -> Int32
    private typealias CopySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?

    private static let fullScreenType = 4

    private static let functions: (connection: MainConnection, copy: CopySpaces)? = {
        guard let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let connection = dlsym(skyLight, "SLSMainConnectionID"),
              let copy = dlsym(skyLight, "SLSCopyManagedDisplaySpaces")
        else { return nil }
        return (unsafeBitCast(connection, to: MainConnection.self), unsafeBitCast(copy, to: CopySpaces.self))
    }()

    /// False when this macOS does not tell.
    public static func isShown(on display: CGDirectDisplayID) -> Bool {
        guard let functions,
              let displays = functions.copy(functions.connection())?.takeRetainedValue() as? [[String: Any]],
              let uuid = CGDisplayCreateUUIDFromDisplayID(display)?.takeRetainedValue()
        else { return false }
        return isShown(on: CFUUIDCreateString(nil, uuid) as String, in: displays)
    }

    public static func isShown(on uuid: String, in displays: [[String: Any]]) -> Bool {
        // Displays that share their Spaces come as a single entry, which may not carry their identifier.
        let display = displays.first { $0["Display Identifier"] as? String == uuid } ?? (displays.count == 1 ? displays.first : nil)
        let space = display?["Current Space"] as? [String: Any]
        return space?["type"] as? Int == fullScreenType
    }
}
