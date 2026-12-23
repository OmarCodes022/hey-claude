import Carbon.HIToolbox
import Foundation

/// A key with its modifiers, written like "control+option+c", "escape" or "f5".
struct Shortcut: Equatable {
    let code: Int
    let modifiers: Int
    let key: String

    private static let named = ["escape": kVK_Escape, "space": kVK_Space, "return": kVK_Return, "tab": kVK_Tab, "delete": kVK_Delete,
                                "up": kVK_UpArrow, "down": kVK_DownArrow, "left": kVK_LeftArrow, "right": kVK_RightArrow,
                                "f1": kVK_F1, "f2": kVK_F2, "f3": kVK_F3, "f4": kVK_F4, "f5": kVK_F5, "f6": kVK_F6, "f7": kVK_F7, "f8": kVK_F8,
                                "f9": kVK_F9, "f10": kVK_F10, "f11": kVK_F11, "f12": kVK_F12, "f13": kVK_F13, "f14": kVK_F14, "f15": kVK_F15,
                                "f16": kVK_F16, "f17": kVK_F17, "f18": kVK_F18, "f19": kVK_F19]
    private static let others = ["esc": "escape", "enter": "return", "backspace": "delete"]
    private static let kinds = [("control", controlKey, "\u{2303}"), ("option", optionKey, "\u{2325}"), ("shift", shiftKey, "\u{21E7}"), ("command", cmdKey, "\u{2318}")]
    private static let short = ["ctrl": "control", "alt": "option", "cmd": "command"]

    /// nil if it is not a key, or one that you need for typing.
    init?(_ text: String) {
        var parts = text.lowercased().split(separator: "+").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let last = parts.popLast() else { return nil }
        var modifiers = 0
        for part in parts {
            guard let kind = Self.kinds.first(where: { $0.0 == Self.short[part] ?? part }) else { return nil }
            modifiers |= kind.1
        }
        let key = Self.others[last] ?? last
        guard let code = Self.named[key] ?? Self.code(typing: key) else { return nil }
        let worksAlone = key == "escape" || key.count > 1 && key.hasPrefix("f")
        guard worksAlone || modifiers & ~shiftKey != 0 else { return nil }
        (self.code, self.modifiers, self.key) = (code, modifiers, key)
    }

    /// As menus show it.
    var label: String {
        Self.kinds.filter { modifiers & $0.1 != 0 }.map(\.2).joined() + (key == "escape" ? "esc" : key.count == 1 ? key.uppercased() : key.capitalized)
    }

    /// In a terminal, Control with a letter already means something.
    var belongsToTerminals: Bool { modifiers == controlKey && key.count == 1 }

    /// Where a letter is depends on the keyboard: Q and A trade places on a French one.
    private static func code(typing letter: String) -> Int? {
        guard letter.count == 1, let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        return data.withUnsafeBytes { layout in
            (0..<128).first { code in
                var dead: UInt32 = 0, count = 0, typed = [UniChar](repeating: 0, count: 4)
                UCKeyTranslate(layout.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(code), UInt16(kUCKeyActionDisplay), 0,
                               UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 4, &count, &typed)
                return count > 0 && String(utf16CodeUnits: typed, count: count).lowercased() == letter
            }
        }
    }
}
