import Carbon.HIToolbox

/// Keys that work in any app, only while they are switched on. Needs no keyboard permission.
final class HotKeys {
    enum Key: UInt32, CaseIterable {
        case talk = 1, dismiss, stop

        /// As it is called in the settings, and what it is without them.
        var name: String { ["talk", "dismiss", "stop"][Int(rawValue) - 1] }
        var usual: String { ["control+option+c", "escape", "control+c"][Int(rawValue) - 1] }
    }

    private static var action: (Key) -> Void = { _ in }
    private var active: [Key: EventHotKeyRef] = [:]
    private var wanted: Set<Key> = []
    private var isResting = false
    private(set) var shortcuts: [Key: Shortcut] = [:]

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

    /// Takes the shortcuts from the settings. Returns what is wrong with them, in words.
    func use(_ texts: [String: String]) -> [String] {
        let on = wanted
        Key.allCases.forEach { set($0, on: false) }
        let (chosen, problems) = Self.read(texts)
        shortcuts = chosen
        on.forEach { set($0, on: true) }
        return problems
    }

    /// "off" leaves a key out. One that cannot work, or that is there twice, is replaced by the usual one.
    static func read(_ texts: [String: String]) -> ([Key: Shortcut], [String]) {
        var chosen: [Key: Shortcut] = [:], problems: [String] = []
        for key in Key.allCases {
            let text = texts[key.name] ?? key.usual
            if text.lowercased() == "off" { continue }
            if let shortcut = Shortcut(text), !chosen.values.contains(shortcut) {
                chosen[key] = shortcut
            } else {
                let usual = Shortcut(key.usual).flatMap { chosen.values.contains($0) ? nil : $0 }
                chosen[key] = usual
                problems.append("The shortcut \u{201C}\(text)\u{201D} for \(key.name) can\u{2019}t be used" + (usual.map { ", so it is \($0.label)" } ?? ""))
            }
        }
        return (chosen, problems)
    }

    /// While a new one is being pressed, the old ones must not act.
    func rest(_ isResting: Bool) {
        self.isResting = isResting
        if isResting { active.values.forEach { UnregisterEventHotKey($0) }; active = [:] } else { wanted.forEach { set($0, on: true) } }
    }

    func set(_ key: Key, on: Bool) {
        if on { wanted.insert(key) } else { wanted.remove(key) }
        if on, !isResting, active[key] == nil, let shortcut = shortcuts[key] {
            var reference: EventHotKeyRef?
            let id = EventHotKeyID(signature: 0x434C_4155, id: key.rawValue)
            RegisterEventHotKey(UInt32(shortcut.code), UInt32(shortcut.modifiers), id, GetApplicationEventTarget(), 0, &reference)
            active[key] = reference
        } else if !on, let reference = active.removeValue(forKey: key) {
            UnregisterEventHotKey(reference)
        }
    }
}
