import CoreAudio
import Foundation

/// Which other apps are using a microphone or playing sound right now.
enum OtherApps {
    /// Many parts of macOS tap audio all the time, so of Apple's own only these count.
    private static let recorders = ["facetime", "avconference", "voicememos", "quicktimeplayer", "safari", "webkit"]
    private static let ownCall = "com.anthropic.claude-code"  // the voice call in our session
    private static let players = ["music", "podcasts", "tv", "quicktimeplayer", "quicklook", "safari", "webkit"]

    private struct App { let id: AudioObjectID, name: String, pid: pid_t, records: Bool, plays: Bool }
    private static var apps: [App] = []

    /// The terminal with our Claude. macOS does not always say the name of what runs in it, and then its call would look like another app.
    static var terminal: pid_t = 0
    private static func program(_ pid: pid_t) -> String {
        var name = [CChar](repeating: 0, count: 256)
        return proc_name(pid, &name, 256) > 0 ? String(cString: name) : String(pid)
    }

    /// Call this once a second. Asking macOS is slow, so all the questions below share one look.
    static func look() {
        let objects: [AudioObjectID] = list(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyProcessObjectList)
        apps = objects.compactMap { object in
            guard (value(object, kAudioProcessPropertyIsRunning) ?? UInt32(1)) != 0 else { return nil }  // most do nothing, and each question takes time
            let records = (value(object, kAudioProcessPropertyIsRunningInput) ?? UInt32(0)) != 0
            let plays = (value(object, kAudioProcessPropertyIsRunningOutput) ?? UInt32(0)) != 0
            guard records || plays, let pid: pid_t = value(object, kAudioProcessPropertyPID), pid != getpid() else { return nil }
            let name = text(object, kAudioProcessPropertyBundleID)
            return App(id: object, name: isBelow(pid, terminal) ? ownCall : name.isEmpty ? "process \(program(pid))" : name, pid: pid, records: records, plays: plays)
        }
    }

    /// Names of apps in a call, or recording a voice message.
    static func recording() -> [String] { apps.filter { $0.records && counts($0, recorders) && $0.name != ownCall }.map(\.name) }

    /// Apps playing music or video. Leaves out alerts, and programs without an app.
    static func playing() -> [AudioObjectID] { apps.filter { $0.plays && counts($0, players) && !$0.name.hasPrefix("process ") }.map(\.id) }

    /// The same without the call itself: Claude must never be made quieter by his own app.
    static func media() -> [AudioObjectID] { let own = Set(call()); return playing().filter { !own.contains($0) } }

    /// The voice call itself, while it plays.
    static func voices() -> [AudioObjectID] { apps.filter { $0.plays && $0.name == ownCall }.map(\.id) }

    /// This app, as Core Audio knows it.
    static func own() -> AudioObjectID? {
        let all: [AudioObjectID] = list(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyProcessObjectList)
        return all.first { (value($0, kAudioProcessPropertyPID) as pid_t?) == getpid() }
    }

    /// The voice call itself, also while it is quiet.
    static func call() -> [AudioObjectID] { apps.filter { $0.name == ownCall }.map(\.id) }

    /// Whether the Claude in this terminal has the microphone. Another one may be in a call or dictation of its own.
    static var isCalling: Bool { apps.contains { $0.records && isBelow($0.pid, terminal) } }

    static func isBelow(_ pid: pid_t, _ parent: pid_t) -> Bool {
        guard parent > 0 else { return false }
        var pid = pid
        for _ in 0..<12 where pid > 1 {
            if pid == parent { return true }
            var info = proc_bsdinfo()
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, Int32(MemoryLayout<proc_bsdinfo>.size)) > 0 else { return false }
            pid = pid_t(info.pbi_ppid)
        }
        return pid == parent
    }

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
