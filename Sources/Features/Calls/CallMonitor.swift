import AppKit
import ApplicationServices
import CoreAudio
import NesosSystem

nonisolated enum CallMonitor {
    struct State: Equatable {
        var microphoneInUse: Bool
        var cameraInUse: Bool
        var isMuted: Bool
    }

    static func state() -> State {
        State(
            microphoneInUse: CaptureDevices.microphoneInUse,
            cameraInUse: CaptureDevices.cameraInUse,
            isMuted: defaultInput().map(isMuted) ?? false
        )
    }

    private static func address(_ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func defaultInput() -> AudioDeviceID? {
        var address = address(kAudioHardwarePropertyDefaultInputDevice)
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return status == noErr && device != 0 ? device : nil
    }

    private static func isMuted(_ device: AudioDeviceID) -> Bool {
        var address = address(kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeInput)
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &muted) == noErr && muted != 0
    }

    @discardableResult
    static func setMuted(_ muted: Bool) -> Bool {
        guard let device = defaultInput() else { return false }
        var address = address(kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeInput)
        var settable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(device, &address, &settable) == noErr, settable.boolValue else { return false }
        var value: UInt32 = muted ? 1 : 0
        return AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value) == noErr
    }

    static let callApps = [
        "com.apple.FaceTime", "us.zoom.xos", "com.microsoft.teams2", "com.microsoft.teams",
        "com.cisco.webexmeetingsapp", "com.tinyspeck.slackmacgap", "com.hnc.Discord",
        "net.whatsapp.WhatsApp", "desktop.WhatsApp", "com.skype.skype", "ru.keepcoder.Telegram",
        "org.whispersystems.signal-desktop", "com.apple.MobileSMS",
    ]

    private struct Shortcut {
        let character: String
        let menuModifiers: Int
        let keyCode: CGKeyCode
        let flags: CGEventFlags
    }

    private static let commandShift: CGEventFlags = [.maskCommand, .maskShift]
    private static let muteShortcuts: [String: Shortcut] = [
        "com.apple.FaceTime": Shortcut(character: "M", menuModifiers: 1, keyCode: 46, flags: commandShift),
        "us.zoom.xos": Shortcut(character: "A", menuModifiers: 1, keyCode: 0, flags: commandShift),
        "com.microsoft.teams2": Shortcut(character: "M", menuModifiers: 1, keyCode: 46, flags: commandShift),
        "com.microsoft.teams": Shortcut(character: "M", menuModifiers: 1, keyCode: 46, flags: commandShift),
        "com.hnc.Discord": Shortcut(character: "M", menuModifiers: 1, keyCode: 46, flags: commandShift),
        "com.tinyspeck.slackmacgap": Shortcut(character: " ", menuModifiers: 1, keyCode: 49, flags: commandShift),
    ]

    @MainActor
    static func canMuteInApp(_ app: NSRunningApplication) -> Bool {
        AXIsProcessTrusted() && muteShortcuts[app.bundleIdentifier ?? ""] != nil
    }

    @MainActor
    static func toggleMuteInApp(_ app: NSRunningApplication) -> Bool {
        guard AXIsProcessTrusted(), let shortcut = muteShortcuts[app.bundleIdentifier ?? ""] else { return false }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        if let item = menuItem(in: element, matching: shortcut),
           AXUIElementPerformAction(item, kAXPressAction as CFString) == .success {
            return true
        }
        let source = CGEventSource(stateID: .hidSystemState)
        for isDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: shortcut.keyCode, keyDown: isDown) else { return false }
            event.flags = shortcut.flags
            event.postToPid(app.processIdentifier)
        }
        return true
    }

    private static func menuItem(in app: AXUIElement, matching shortcut: Shortcut) -> AXUIElement? {
        func value(_ element: AXUIElement, _ attribute: String) -> AnyObject? {
            var result: AnyObject?
            AXUIElementCopyAttributeValue(element, attribute as CFString, &result)
            return result
        }
        func children(_ element: AXUIElement) -> [AXUIElement] {
            value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
        }
        guard let bar = value(app, kAXMenuBarAttribute) else { return nil }
        for menu in children(bar as! AXUIElement) {
            for list in children(menu) {
                for item in children(list) {
                    let character = value(item, kAXMenuItemCmdCharAttribute) as? String
                    let modifiers = value(item, kAXMenuItemCmdModifiersAttribute) as? Int
                    if character?.uppercased() == shortcut.character, modifiers == shortcut.menuModifiers {
                        return item
                    }
                }
            }
        }
        return nil
    }

    @MainActor
    static func callApp() -> NSRunningApplication? {
        let workspace = NSWorkspace.shared
        if let front = workspace.frontmostApplication, callApps.contains(front.bundleIdentifier ?? "") {
            return front
        }
        let running = workspace.runningApplications
        for id in callApps {
            if let app = running.first(where: { $0.bundleIdentifier == id }) { return app }
        }
        return nil
    }
}
