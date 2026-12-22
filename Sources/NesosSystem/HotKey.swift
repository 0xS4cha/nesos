import AppKit
import Carbon.HIToolbox

nonisolated public struct KeyCombo: Hashable, Sendable {
    public let code: UInt32
    public let modifiers: NSEvent.ModifierFlags

    static let allowed: NSEvent.ModifierFlags = [.control, .option, .shift, .command]

    public init(code: Int, modifiers: NSEvent.ModifierFlags = []) {
        self.code = UInt32(code)
        self.modifiers = modifiers.intersection(Self.allowed)
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(code)
        hasher.combine(modifiers.rawValue)
    }

    /// The key that types this letter on the user's keyboard.
    @MainActor
    public init?(letter: String, modifiers: NSEvent.ModifierFlags) {
        guard let code = (UInt32(0)..<51).first(where: { Self.letter(for: $0) == letter }) else { return nil }
        self.init(code: Int(code), modifiers: modifiers)
    }

    /// As saved in the preferences: "49:262144".
    public init?(_ text: String) {
        let parts = text.split(separator: ":")
        guard parts.count == 2, let code = UInt32(parts[0]), code < 128, let modifiers = UInt(parts[1]) else { return nil }
        self.init(code: Int(code), modifiers: NSEvent.ModifierFlags(rawValue: modifiers))
    }

    public var text: String { "\(code):\(modifiers.rawValue)" }

    /// A bare letter would be taken from every app.
    public var isSafe: Bool {
        !modifiers.isDisjoint(with: [.control, .option, .command]) || Self.functionKeys.contains(Int(code))
    }

    var carbonModifiers: UInt32 {
        var result = 0
        if modifiers.contains(.control) { result |= controlKey }
        if modifiers.contains(.option) { result |= optionKey }
        if modifiers.contains(.shift) { result |= shiftKey }
        if modifiers.contains(.command) { result |= cmdKey }
        return UInt32(result)
    }

    private static let functionKeys = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]

    private static let names: [Int: String] = [
        kVK_Return: "↩", kVK_ANSI_KeypadEnter: "⌅", kVK_Tab: "⇥", kVK_Space: "␣", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
        kVK_Escape: "⎋", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
    ]

    @MainActor
    public var label: String {
        var result = ""
        if modifiers.contains(.control) { result += "⌃" }
        if modifiers.contains(.option) { result += "⌥" }
        if modifiers.contains(.shift) { result += "⇧" }
        if modifiers.contains(.command) { result += "⌘" }
        if let name = Self.names[Int(code)] { return result + name }
        if let index = Self.functionKeys.firstIndex(of: Int(code)) { return result + "F\(index + 1)" }
        return result + (Self.letter(for: code) ?? "#\(code)")
    }

    /// The letter on the user's own keyboard: the same code is A or Q depending on the layout.
    @MainActor
    private static func letter(for code: UInt32) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes { bytes in
            UCKeyTranslate(
                bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress, UInt16(code), UInt16(kUCKeyActionDisplay), 0,
                UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, characters.count, &length, &characters
            )
        }
        guard status == noErr, length > 0 else { return nil }
        let text = String(utf16CodeUnits: characters, count: length).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text.uppercased()
    }
}

/// A key taken from the whole system for as long as this object lives.
@MainActor
public final class HotKey {
    private static let signature: OSType = 0x4E45_534F
    private static var actions: [UInt32: () -> Void] = [:]
    private static var nextID: UInt32 = 1
    private static var handler: EventHandlerRef?

    private let id: UInt32
    private var reference: EventHotKeyRef?

    public init?(_ combo: KeyCombo, action: @escaping () -> Void) {
        Self.install()
        id = Self.nextID
        Self.nextID += 1
        let status = RegisterEventHotKey(
            combo.code, combo.carbonModifiers, EventHotKeyID(signature: Self.signature, id: id),
            GetEventDispatcherTarget(), 0, &reference
        )
        guard status == noErr else { return nil }
        Self.actions[id] = action
    }

    isolated deinit {
        if let reference { UnregisterEventHotKey(reference) }
        Self.actions[id] = nil
    }

    private static func install() {
        guard handler == nil else { return }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, _ in
            var key = EventHotKeyID()
            GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                nil, MemoryLayout<EventHotKeyID>.size, nil, &key
            )
            let id = key.id
            guard key.signature == 0x4E45_534F else { return OSStatus(eventNotHandledErr) }
            MainActor.assumeIsolated { HotKey.actions[id]?() }
            return noErr
        }, 1, &type, nil, &handler)
    }
}
