import AppKit
import ApplicationServices

/// Claude Voice's hands. A separate, tiny app, because macOS asks for the Accessibility switch again whenever an
/// app changes. This one only knows basic moves and should rarely change: everything clever is in Python.
/// It connects to Claude Voice and to nothing else, and stops when Claude Voice does.
@main
enum Main {
    static func main() {
        guard CommandLine.arguments.count == 2, let link = Link(path: CommandLine.arguments[1]) else {
            fatalError("usage: ClaudeVoiceHands <socket>")
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let hands = Hands()
        link.send(["hello": "hands"])
        link.read({ message in
            var answer = hands.run(message)
            answer["id"] = message["id"]
            link.send(answer)
        }, closed: { exit(0) })
        app.run()
    }
}

final class Hands {
    private let elements = Elements()

    func run(_ message: [String: Any]) -> [String: Any] {
        let move = message["do"] as? String ?? ""
        if move == "status" {
            let ask = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: message["ask"] as? Bool ?? false]
            return ["ok": AXIsProcessTrustedWithOptions(ask as CFDictionary)]
        }
        guard AXIsProcessTrusted() else { return ["ok": false, "error": "not allowed"] }
        let element = message["element"] as? Int ?? 0
        let text = message["text"] as? String
        switch move {
        case "press": return ["ok": elements.press(element)]
        case "focus": return ["ok": elements.focus(element)]
        case "set": return ["ok": elements.setValue(element, to: text ?? "")]
        default: break
        }
        guard let app = running(message["app"] as? String ?? "") else { return ["ok": false, "error": "not running"] }
        switch move {
        case "find":
            let found = elements.find(app: app, role: message["role"] as? String, text: text,
                                      limit: message["limit"] as? Int ?? 200)
            return ["ok": true, "elements": found]
        case "menu": return ["ok": elements.menu(app: app, path: message["path"] as? [String] ?? [])]
        case "type": return ["ok": type(text ?? "", into: app)]
        case "key":
            let flags = CGEventFlags(rawValue: UInt64(message["flags"] as? Int ?? 0))
            return ["ok": key(CGKeyCode(message["code"] as? Int ?? 0), flags, into: app)]
        case "front": return ["ok": app.activate()]
        default: return ["ok": false, "error": "unknown move"]
        }
    }

    /// By bundle identifier or by name.
    private func running(_ name: String) -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first {
            $0.bundleIdentifier?.lowercased() == name.lowercased() || $0.localizedName?.lowercased() == name.lowercased()
        }
    }

    private func type(_ text: String, into app: NSRunningApplication) -> Bool {
        for character in text {
            let units = Array(String(character).utf16)
            for down in [true, false] {
                guard let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down) else { return false }
                event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
                event.postToPid(app.processIdentifier)
            }
            usleep(8_000)
        }
        return true
    }

    private func key(_ code: CGKeyCode, _ flags: CGEventFlags, into app: NSRunningApplication) -> Bool {
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down) else { return false }
            event.flags = flags
            event.postToPid(app.processIdentifier)
            usleep(20_000)
        }
        return true
    }
}
