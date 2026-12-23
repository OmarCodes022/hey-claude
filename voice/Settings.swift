import Foundation

/// Plain settings in one small file, in ~/Library/Application Support/Claude Voice.
final class Settings {
    static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Claude Voice")
    private static let file = folder.appendingPathComponent("settings.json")

    private var values: [String: Any] = [:]
    private var savedAt: Date?

    init() {
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        _ = reload()
    }

    /// Reads the file again if somebody changed it. A file with a mistake in it changes nothing.
    func reload() -> Bool {
        let date = (try? FileManager.default.attributesOfItem(atPath: Self.file.path))?[.modificationDate] as? Date
        guard date != savedAt else { return false }
        savedAt = date
        guard let new = (try? JSONSerialization.jsonObject(with: Data(contentsOf: Self.file))) as? [String: Any] else { return false }
        values = new
        return true
    }

    /// Where Claude works. Claude Code has to trust this folder.
    var folder: String { (text("folder") ?? "~" as String).replacingOccurrences(of: "~", with: NSHomeDirectory(), options: .anchored) }
    var claude: String { text("claude") ?? "claude" }
    var model: String { text("model") ?? "sonnet" }
    /// How long it thinks. Quick answers matter most here, and background agents do the hard work.
    var effort: String { text("effort") ?? "low" }
    /// How much Claude asks: "auto" lets it judge by itself, "manual" asks for every change.
    var permissions: String { text("permissions") ?? "auto" }
    /// Claude never asks. Claude Code wants you to accept that once on its screen.
    var hasFullAccess: Bool {
        get { permissions == Self.never }
        set { save("permissions", newValue ? Self.never : nil) }
    }
    private static let never = "bypassPermissions"
    /// Claude also takes spoken requests while the Mac is locked.
    var whileLocked: Bool {
        get { values["while_locked"] as? Bool ?? false }
        set { save("while_locked", newValue) }
    }
    /// "claude" or "hey-claude"
    var wake: String { text("wake") ?? "claude" }
    /// Seconds it listens after its name, and after it said something. 0: always say the name.
    var listenSeconds: Double { number("listen_seconds") ?? Flow.usual }
    /// For "talk", "dismiss" and "stop", like "control+option+c", or "off".
    var shortcuts: [String: String] { values["shortcuts"] as? [String: String] ?? [:] }
    /// Trained on a voice, so it stays outside the app.
    var wakeSound: URL { Self.folder.appendingPathComponent("\(wake).bin") }
    var wakeSoundOver: URL { Self.folder.appendingPathComponent("\(wake)-over.bin") }

    /// The conversation that goes on after a restart.
    var session: String? {
        get { text("session") }
        set { save("session", newValue) }
    }

    private func save(_ key: String, _ value: Any?) {
        _ = reload()  // so that nothing you changed is lost
        values[key] = value
        let data = try? JSONSerialization.data(withJSONObject: values, options: [.prettyPrinted, .sortedKeys])
        try? data?.write(to: Self.file, options: .atomic)
    }

    private func number(_ key: String) -> Double? { (values[key] as? NSNumber)?.doubleValue }
    private func text(_ key: String) -> String? { values[key] as? String }
}
