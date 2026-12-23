import AppKit
import ApplicationServices

@_silgen_name("_AXUIElementGetWindow")
private func windowNumber(_ element: AXUIElement, _ number: UnsafeMutablePointer<CGWindowID>) -> AXError

/// Reads and presses what is inside other apps' windows, the way a screen reader does.
final class Elements {
    private var known: [Int: (element: AXUIElement, pid: pid_t)] = [:]
    private var next = 1

    /// Everything in an app's windows that fits, in reading order.
    func find(app: NSRunningApplication, role: String?, text: String?, limit: Int) -> [[String: Any]] {
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 2)
        AXUIElementSetAttributeValue(root, "AXManualAccessibility" as CFString, kCFBooleanTrue)  // for Electron apps
        known.removeAll()
        var found: [[String: Any]] = []
        var waiting: [AXUIElement] = (attribute(root, kAXWindowsAttribute) as [AXUIElement]? ?? []).reversed()
        let deadline = Date().addingTimeInterval(4)
        while let element = waiting.popLast(), found.count < limit, Date() < deadline {
            let kind: String = attribute(element, kAXRoleAttribute) ?? ""
            let name = label(of: element)
            let fits = (role == nil || kind == role) && (text == nil || name.localizedCaseInsensitiveContains(text!))
            if fits, !name.isEmpty || role != nil {
                known[next] = (element, app.processIdentifier)
                let area = frame(of: element)
                found.append(["id": next, "role": kind, "text": String(name.prefix(200)),
                              "frame": [area.minX, area.minY, area.width, area.height].map { Int($0) }])
                next += 1
            }
            waiting.append(contentsOf: (attribute(element, kAXChildrenAttribute) as [AXUIElement]? ?? []).reversed())
        }
        return found
    }

    /// Press it properly if it can be pressed, else click in the middle of it without moving the mouse.
    func press(_ id: Int) -> Bool {
        guard let (element, pid) = known[id] else { return false }
        if AXUIElementPerformAction(element, kAXPressAction as CFString) == .success { return true }
        let area = frame(of: element)
        guard area.width > 0 else { return false }
        var number: CGWindowID = 0
        _ = windowNumber(element, &number)
        for type in [CGEventType.leftMouseDown, .leftMouseUp] {
            guard let event = CGEvent(mouseEventSource: nil, mouseType: type,
                                      mouseCursorPosition: CGPoint(x: area.midX, y: area.midY), mouseButton: .left)
            else { return false }
            event.setIntegerValueField(.mouseEventClickState, value: 1)
            event.setIntegerValueField(.mouseEventWindowUnderMousePointer, value: Int64(number))
            event.setIntegerValueField(.mouseEventWindowUnderMousePointerThatCanHandleThisEvent, value: Int64(number))
            event.postToPid(pid)
            usleep(40_000)
        }
        return true
    }

    func focus(_ id: Int) -> Bool {
        guard let (element, _) = known[id] else { return false }
        return AXUIElementSetAttributeValue(element, kAXFocusedAttribute as CFString, kCFBooleanTrue) == .success
    }

    func setValue(_ id: Int, to text: String) -> Bool {
        guard let (element, _) = known[id] else { return false }
        return AXUIElementSetAttributeValue(element, kAXValueAttribute as CFString, text as CFString) == .success
    }

    /// Press a menu item, such as ["File", "New Window"].
    func menu(app: NSRunningApplication, path: [String]) -> Bool {
        let root = AXUIElementCreateApplication(app.processIdentifier)
        guard var current: AXUIElement = attribute(root, kAXMenuBarAttribute) else { return false }
        for title in path {
            var level: [AXUIElement] = attribute(current, kAXChildrenAttribute) ?? []
            if level.count == 1, let role: String = attribute(level[0], kAXRoleAttribute), role == kAXMenuRole {
                level = attribute(level[0], kAXChildrenAttribute) ?? []
            }
            guard let match = level.first(where: { label(of: $0).lowercased() == title.lowercased() }) else { return false }
            current = match
        }
        return AXUIElementPerformAction(current, kAXPressAction as CFString) == .success
    }

    private func label(of element: AXUIElement) -> String {
        for name in [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute, kAXPlaceholderValueAttribute] {
            if let text: String = attribute(element, name), !text.isEmpty { return text }
        }
        return ""
    }

    private func frame(of element: AXUIElement) -> CGRect {
        var area = CGRect.zero
        if let value: AXValue = attribute(element, kAXPositionAttribute) { AXValueGetValue(value, .cgPoint, &area.origin) }
        if let value: AXValue = attribute(element, kAXSizeAttribute) { AXValueGetValue(value, .cgSize, &area.size) }
        return area
    }

    private func attribute<T>(_ element: AXUIElement, _ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? T
    }
}
