import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// The recorder of macOS, opened with ⇧⌘5. Other apps that record or share the screen are not concerned.
public enum ScreenRecorder {
    @MainActor
    public static var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.screencaptureui").isEmpty
    }

    /// Presses ⌃⌘⎋, the shortcut of macOS that ends a recording and saves it. Needs Accessibility.
    public static func stop() {
        for key in stopKeys() { key.post(tap: .cghidEventTap) }
    }

    static func stopKeys() -> [CGEvent] {
        let source = CGEventSource(stateID: .hidSystemState)
        return [true, false].compactMap { isDown in
            let key = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Escape), keyDown: isDown)
            key?.flags = [.maskCommand, .maskControl]
            return key
        }
    }
}
