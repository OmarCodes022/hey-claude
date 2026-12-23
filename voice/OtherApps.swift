import CoreAudio
import Foundation

/// Which other apps are using a microphone or playing sound right now.
enum OtherApps {
    /// Many parts of macOS tap audio all the time, so of Apple's own only these count.
    private static let recorders = ["facetime", "avconference", "voicememos", "quicktimeplayer", "safari", "webkit"]
    private static let ownCall = "com.anthropic.claude-code"  // the voice call in our session
    private static let players = ["music", "podcasts", "tv", "quicktimeplayer", "safari", "webkit"]

    private struct App { let id: AudioObjectID, name: String, records: Bool, plays: Bool }
    private static var apps: [App] = []

    /// Call this once a second. Asking macOS is slow, so all the questions below share one look.
    static func look() {
        let objects: [AudioObjectID] = list(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyProcessObjectList)
        apps = objects.compactMap { object in
            let records = (value(object, kAudioProcessPropertyIsRunningInput) ?? UInt32(0)) != 0
            let plays = (value(object, kAudioProcessPropertyIsRunningOutput) ?? UInt32(0)) != 0
            guard records || plays, let pid: pid_t = value(object, kAudioProcessPropertyPID), pid != getpid() else { return nil }
            let name = text(object, kAudioProcessPropertyBundleID)
            return App(id: object, name: name.isEmpty ? "process \(pid)" : name, records: records, plays: plays)
        }
    }

    /// Names of apps in a call, or recording a voice message.
    static func recording() -> [String] { apps.filter { $0.records && counts($0, recorders) && $0.name != ownCall }.map(\.name) }

    /// Apps playing music or video. Leaves out alerts, and programs without an app.
    static func playing() -> [AudioObjectID] { apps.filter { $0.plays && counts($0, players) && !$0.name.hasPrefix("process ") }.map(\.id) }

    /// The voice call itself, while it plays.
    static func voices() -> [AudioObjectID] { apps.filter { $0.plays && $0.name == ownCall }.map(\.id) }

    /// The voice call itself, also while it is quiet.
    static func call() -> [AudioObjectID] { apps.filter { $0.name == ownCall }.map(\.id) }

    /// Of Apple's own programs only some.
    private static func counts(_ app: App, _ apple: [String]) -> Bool {
        let name = app.name.lowercased()
        return name != "local.claude-voice" && (!name.hasPrefix("com.apple.") || apple.contains { name.hasPrefix("com.apple.\($0)") })
    }

    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    static func list<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [T] {
        var address = address(selector, scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        return Array(unsafeUninitializedCapacity: Int(size) / MemoryLayout<T>.stride) { buffer, count in
            let status = AudioObjectGetPropertyData(object, &address, 0, nil, &size, buffer.baseAddress!)
            count = status == noErr ? Int(size) / MemoryLayout<T>.stride : 0
        }
    }

    static func value<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> T? {
        (list(object, selector) as [T]).first
    }

    static func text(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String {
        var address = address(selector)
        var size = UInt32(MemoryLayout<CFString?>.size)
        var name: Unmanaged<CFString>?
        let status = withUnsafeMutablePointer(to: &name) {
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0)
        }
        return status == noErr ? (name?.takeRetainedValue() as String? ?? "") : ""
    }
}
