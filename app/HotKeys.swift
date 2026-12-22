import Carbon.HIToolbox

/// Keys that work in any app, only while they are switched on. Needs no keyboard permission.
final class HotKeys {
    enum Key: UInt32, CaseIterable {
        case escape = 1, send, listen

        var code: Int { [.escape: kVK_Escape, .send: kVK_Return, .listen: kVK_ANSI_C][self]! }
        var modifiers: Int { self == .listen ? controlKey | optionKey : 0 }
    }

    private static var action: (Key) -> Void = { _ in }
    private var active: [Key: EventHotKeyRef] = [:]

    init(action: @escaping (Key) -> Void) {
        Self.action = action
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            if let key = Key(rawValue: id.id) { HotKeys.action(key) }
            return noErr
        }, 1, &event, nil, nil)
    }

    func set(_ key: Key, on: Bool) {
        if on, active[key] == nil {
            var reference: EventHotKeyRef?
            let id = EventHotKeyID(signature: 0x434C_4155, id: key.rawValue)
            RegisterEventHotKey(UInt32(key.code), UInt32(key.modifiers), id, GetApplicationEventTarget(), 0, &reference)
            active[key] = reference
        } else if !on, let reference = active.removeValue(forKey: key) {
            UnregisterEventHotKey(reference)
        }
    }
}
