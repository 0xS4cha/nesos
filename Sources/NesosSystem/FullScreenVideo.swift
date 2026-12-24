import CoreGraphics
import Foundation
import IOKit.pwr_mgt

/// Tells whether someone watches a video in full screen: an app fills the display, and keeps it awake as players do.
public struct FullScreenVideo {
    private var player: pid_t?

    public init() {}

    /// Paused, the video is still being watched: it counts until its window no longer fills the display.
    public mutating func isWatched(filling app: pid_t?, keepsDisplayAwake: (pid_t) -> Bool) -> Bool {
        if player == nil || player != app { player = app.flatMap { keepsDisplayAwake($0) ? $0 : nil } }
        return player != nil
    }

    public mutating func isWatched(on display: CGDirectDisplayID, topInset: CGFloat) -> Bool {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let app = Self.app(filling: CGDisplayBounds(display), topInset: topInset, in: windows)
        return isWatched(filling: app) { Self.keepsDisplayAwake($0, in: Self.assertions()) }
    }

    /// A browser in full screen keeps its tabs above the page, in windows of their own. Over a video, the page fills all there is
    /// below the camera housing.
    public static func app(filling display: CGRect, topInset: CGFloat, in windows: [[String: Any]]) -> pid_t? {
        let tolerance: CGFloat = 2
        let window = windows.first { window in
            guard window[kCGWindowLayer as String] as? Int == 0, window[kCGWindowAlpha as String] as? Double ?? 1 > 0,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { return false }
            return frame.minX <= display.minX + tolerance && frame.maxX >= display.maxX - tolerance
                && frame.minY <= display.minY + topInset + tolerance && frame.maxY >= display.maxY - tolerance
        }
        return window?[kCGWindowOwnerPID as String] as? pid_t
    }

    public static func keepsDisplayAwake(_ app: pid_t, in assertions: [pid_t: [[String: Any]]]) -> Bool {
        // The second is the older name of the first, still used by Chrome.
        let types = [kIOPMAssertPreventUserIdleDisplaySleep, kIOPMAssertionTypeNoDisplaySleep]
        return assertions[app]?.contains { types.contains($0[kIOPMAssertionTypeKey] as? String ?? "") } == true
    }

    private static func assertions() -> [pid_t: [[String: Any]]] {
        var assertions: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&assertions) == kIOReturnSuccess else { return [:] }
        return assertions?.takeRetainedValue() as? [pid_t: [[String: Any]]] ?? [:]
    }
}
