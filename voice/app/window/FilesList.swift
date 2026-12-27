import AppKit
import ApplicationServices

/// The way into the list "Full Disk Access". Since macOS 27.3, the link for it ends at the page around it. By then you have allowed this app to use
/// others, so it goes the last step like you would: it presses that one row. It only opens the list. The switch in it is yours.
enum FilesList {
    private static let settings = "com.apple.systempreferences"
    private static let texts = "/System/Library/ExtensionKit/Extensions/SecurityPrivacyExtension.appex/Contents/Resources/Localizable.loctable"

    /// How macOS calls the list, in all of its languages.
    static let names: Set<String> = {
        let all = NSDictionary(contentsOfFile: texts) as? [String: Any] ?? [:]
        return Set(all.values.compactMap { ($0 as? [String: Any])?["ALL_FILES"] as? String }).union([MacAccess.files.page])
    }()
    /// The row has the number of apps behind its name: "Full Disk Access, 1".
    static func isRow(_ title: String, _ names: Set<String> = names) -> Bool {
        names.contains { name in title.hasPrefix(name) && title.dropFirst(name.count).first.map { !$0.isLetter && !$0.isNumber && $0 != "-" } ?? true }
    }

    /// Runs in a program of its own that has just started, since that one surely knows the switch you have just turned on. It waits until the page is
    /// there, presses once, and looks whether the list has come. Gives back whether it is open.
    static func open(within seconds: Double = 6) -> Bool {
        let last = Date.now + seconds
        var pressedAt = Date.distantPast
        while Date.now < last {
            if AXIsProcessTrusted(), let app = NSRunningApplication.runningApplications(withBundleIdentifier: settings).first, let window = windows(app).first {
                if isRow(text(window, kAXTitleAttribute)) { return true }
                // Once more only when nothing has come of it, so that nothing is pressed twice.
                if -pressedAt.timeIntervalSinceNow > 2.5, let row = row(in: window) { AXUIElementPerformAction(row, kAXPressAction as CFString); pressedAt = .now }
            }
            usleep(120_000)
        }
        return false
    }

    private static func windows(_ app: NSRunningApplication) -> [AXUIElement] { get(AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute) as? [AXUIElement] ?? [] }
    private static func get(_ e: AXUIElement, _ name: String) -> AnyObject? { var v: AnyObject?; return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil }
    private static func text(_ e: AXUIElement, _ name: String) -> String { get(e, name) as? String ?? "" }
    private static func row(in e: AXUIElement, _ depth: Int = 0) -> AXUIElement? {
        if text(e, kAXRoleAttribute) == kAXButtonRole, isRow(text(e, kAXTitleAttribute)) || isRow(text(e, kAXDescriptionAttribute)) { return e }
        guard depth < 30 else { return nil }
        for kid in get(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] { if let hit = row(in: kid, depth + 1) { return hit } }
        return nil
    }
}
