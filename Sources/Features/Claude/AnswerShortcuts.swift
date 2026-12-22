import Carbon.HIToolbox

/// ⌃⌥⌘↩ allows and ⌃⌥⌘⌫ denies. The keys are taken only while a permission card is on screen.
@MainActor
final class AnswerShortcuts {
    static let allow = "⌃⌥⌘↩"
    static let deny = "⌃⌥⌘⌫"

    private static weak var active: AnswerShortcuts?
    private static var handler: EventHandlerRef?
    private var keys: [EventHotKeyRef] = []
    private var action: ((Bool) -> Void)?

    func start(_ action: @escaping (_ allows: Bool) -> Void) {
        stop()
        self.action = action
        Self.active = self
        Self.install()
        for (id, code) in [(UInt32(1), kVK_Return), (UInt32(2), kVK_Delete)] {
            var key: EventHotKeyRef?
            let name = EventHotKeyID(signature: 0x4E45_534F, id: id)
            RegisterEventHotKey(UInt32(code), UInt32(controlKey | optionKey | cmdKey), name, GetEventDispatcherTarget(), 0, &key)
            if let key { keys.append(key) }
        }
    }

    func stop() {
        keys.forEach { UnregisterEventHotKey($0) }
        keys = []
        action = nil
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
            MainActor.assumeIsolated { AnswerShortcuts.active?.action?(id == 1) }
            return noErr
        }, 1, &type, nil, &handler)
    }
}
