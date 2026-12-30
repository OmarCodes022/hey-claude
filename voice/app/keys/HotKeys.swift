import Carbon.HIToolbox

/// Keys that work in any app, only while they are switched on. Needs no keyboard permission.
final class HotKeys {
    enum Key: UInt32, CaseIterable {
        case talk = 1, dismiss, stop, yes, no
        static let allCases = [talk, dismiss, stop]  // those one can choose. Yes and no only work while a question waits

        /// As it is called in the settings, and what it is without them.
        var name: String { ["talk", "dismiss", "stop", "yes", "no"][Int(rawValue) - 1] }
        var words: Phrase { Phrase(key: name) }
        var usual: String { ["option+c", "escape", "control+c", "control+option+y", "control+option+n"][Int(rawValue) - 1] }
    }

    private static var changed: (Key, _ isDown: Bool) -> Void = { _, _ in }
    private var active: [Key: EventHotKeyRef] = [:]
    private var doubles: Set<Key> = []  // those that are a double tap, and on
    private lazy var watch = TapWatch { [weak self] in self?.tapped($0) }
    private var dismissWhileHeld: EventHotKeyRef?
    private var isTalkDown = false
    private let action: (Key) -> Void, released: () -> Void, spoiled: () -> Void
    private var wanted: Set<Key> = []
    private var isResting = false
    private(set) var shortcuts: [Key: Shortcut] = [:]

    /// released: the talk key was let go. spoiled: it was the beginning of another shortcut.
    init(released: @escaping () -> Void = {}, spoiled: @escaping () -> Void = {}, action: @escaping (Key) -> Void) {
        (self.action, self.released, self.spoiled) = (action, released, spoiled)
        Self.changed = { [weak self] in self?.change($0, isDown: $1) }
        let kinds = [kEventHotKeyPressed, kEventHotKeyReleased].map { EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0)) }
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            if let key = Key(rawValue: id.id) { HotKeys.changed(key, GetEventKind(event) == UInt32(kEventHotKeyPressed)) }
            return noErr
        }, kinds.count, kinds, nil, nil)
    }

    private func change(_ key: Key, isDown: Bool) {
        if key == .talk { isTalkDown = isDown }
        if isDown { action(key) } else if key == .talk { released() }
    }

    /// Talking begins with the second tap, because it can be held. The others wait for its end: it could still become another shortcut.
    private func tapped(_ event: DoubleTap.Event) {
        func key(_ modifier: Int) -> Key? { doubles.first { shortcuts[$0]?.modifiers == modifier } }
        switch event {
        case .down(let modifier): if key(modifier) == .talk, !Lock.isOn { change(.talk, isDown: true) }
        case .up(let modifier, let isShort):
            if key(modifier) == .talk { if isTalkDown { change(.talk, isDown: false) } }
            else if let key = key(modifier), isShort, !Lock.isOn { action(key) }
        case .spoiled(let modifier): if key(modifier) == .talk, isTalkDown { isTalkDown = false; spoiled() }
        }
    }

    /// Whether the keyboard says so. For when macOS does not tell that it was let go. A double tap always gets its end.
    var isTalkPressed: Bool { shortcuts[.talk].map { !$0.isDouble && Self.isPressed(CGKeyCode($0.code)) } ?? false }
    /// Another one in tests: nobody holds a real key there.
    nonisolated(unsafe) static var isPressed: (CGKeyCode) -> Bool = { CGEventSource.keyState(.combinedSessionState, key: $0) }
    var hasDouble: Bool { shortcuts.values.contains(where: \.isDouble) }

    private var isTaking = false
    private func watchTaps() { if !isTaking { watch.isOn = !isResting && !doubles.isEmpty } }

    /// Nobody will say any more that it was let go.
    private func loseTalk() { if isTalkDown { change(.talk, isDown: false) } }

    /// While you hold the talk key, the one for dismiss comes together with its modifiers.
    func holdsTalk(_ isHeld: Bool) {
        if let old = dismissWhileHeld { UnregisterEventHotKey(old); dismissWhileHeld = nil }
        guard isHeld, !isResting, let talk = shortcuts[.talk], let dismiss = shortcuts[.dismiss], !dismiss.isDouble else { return }
        let modifiers = talk.modifiers | dismiss.modifiers
        if modifiers != dismiss.modifiers, modifiers != cmdKey | optionKey { dismissWhileHeld = Self.register(.dismiss, dismiss.code, modifiers) }  // with these two, Escape is macOS' own
    }

    private static func register(_ key: Key, _ code: Int, _ modifiers: Int) -> EventHotKeyRef? {
        var reference: EventHotKeyRef?
        RegisterEventHotKey(UInt32(code), UInt32(modifiers), EventHotKeyID(signature: 0x434C_4155, id: key.rawValue), GetApplicationEventTarget(), 0, &reference)
        return reference
    }

    /// Takes the shortcuts from the settings. Returns what is wrong with them, in words.
    func use(_ texts: [String: String]) -> [Phrase] {
        let on = wanted, (chosen, problems) = Self.read(texts)
        if isTalkDown, chosen == shortcuts { return problems }  // you hold it, and nothing changed
        loseTalk()
        isTaking = true  // so that two taps which have just begun still count
        (Key.allCases + [.yes, .no]).forEach { set($0, on: false) }
        shortcuts = chosen
        on.forEach { set($0, on: true) }
        isTaking = false
        watchTaps()
        return problems
    }

    /// "off" leaves a key out. One that cannot work, or that is there twice, is replaced by the usual one.
    static func read(_ texts: [String: String]) -> ([Key: Shortcut], [Phrase]) {
        var chosen: [Key: Shortcut] = [:], problems: [Phrase] = []
        for key in Key.allCases {
            let text = texts[key.name] ?? key.usual
            if text.lowercased() == "off" { continue }
            if let shortcut = Shortcut(text), !chosen.values.contains(shortcut) {
                chosen[key] = shortcut
            } else {
                let usual = Shortcut(key.usual).flatMap { chosen.values.contains($0) ? nil : $0 }
                chosen[key] = usual
                let instead: Phrase = usual.map { ", so it is \($0.name)" } ?? ""
                problems.append("The shortcut \u{201C}\(text)\u{201D} for \(key.words) can\u{2019}t be used\(instead)")
            }
        }
        for key in [Key.yes, .no] { chosen[key] = Shortcut(key.usual).flatMap { chosen.values.contains($0) ? nil : $0 } }
        return (chosen, problems)
    }

    /// While a new one is being pressed, the old ones must not act.
    func rest(_ isResting: Bool) {
        if isResting { loseTalk() }
        self.isResting = isResting
        watchTaps()
        if isResting { active.values.forEach { UnregisterEventHotKey($0) }; active = [:] } else { wanted.forEach { set($0, on: true) } }
    }

    func set(_ key: Key, on: Bool) {
        if on { wanted.insert(key) } else { wanted.remove(key) }
        if on ? shortcuts[key]?.isDouble == true : doubles.contains(key) {
            if on { doubles.insert(key) } else { doubles.remove(key) }
            watchTaps()
        } else if on, !isResting, active[key] == nil, let shortcut = shortcuts[key] {
            active[key] = Self.register(key, shortcut.code, shortcut.modifiers)
        } else if !on, let reference = active.removeValue(forKey: key) {
            UnregisterEventHotKey(reference)
        }
    }
}
