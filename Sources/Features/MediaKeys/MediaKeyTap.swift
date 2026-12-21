import AppKit
import CoreGraphics

enum MediaKey: Int {
    case soundUp = 0
    case soundDown = 1
    case brightnessUp = 2
    case brightnessDown = 3
    case mute = 7
}

@MainActor
final class MediaKeyTap {
    typealias Handler = @MainActor (_ key: MediaKey, _ fine: Bool) -> Bool

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var box: Unmanaged<HandlerBox>?

    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func requestTrust() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    @discardableResult
    func start(_ handler: @escaping Handler) -> Bool {
        guard tap == nil else { return true }
        let box = Unmanaged.passRetained(HandlerBox(handler: handler))
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(1) << 14,
            callback: { _, type, event, userInfo in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                let box = Unmanaged<HandlerBox>.fromOpaque(userInfo).takeUnretainedValue()
                return box.handle(type: type, event: event)
            },
            userInfo: box.toOpaque()
        ) else {
            box.release()
            return false
        }
        box.takeUnretainedValue().tap = tap
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.source = source
        self.box = box
        return true
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        box?.release()
        tap = nil
        source = nil
        box = nil
    }

    private nonisolated final class HandlerBox: @unchecked Sendable {
        let handler: Handler
        var tap: CFMachPort?
        private var swallowed: Set<MediaKey> = []

        init(handler: @escaping Handler) { self.handler = handler }

        func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
            let pass = Unmanaged.passUnretained(event)
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
                return pass
            }
            guard let nsEvent = NSEvent(cgEvent: event), nsEvent.subtype.rawValue == 8 else { return pass }
            let data = nsEvent.data1
            guard let key = MediaKey(rawValue: (data & 0xFFFF_0000) >> 16) else { return pass }
            let isDown = (data & 0xFF00) >> 8 == 0x0A
            let fine = nsEvent.modifierFlags.contains([.option, .shift])

            if isDown {
                let handled = MainActor.assumeIsolated { handler(key, fine) }
                guard handled else { return pass }
                swallowed.insert(key)
                return nil
            }
            return swallowed.remove(key) == nil ? pass : nil
        }
    }
}
