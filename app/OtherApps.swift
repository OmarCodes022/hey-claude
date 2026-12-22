import CoreAudio
import Foundation

/// Which other apps are using a microphone or playing sound right now.
enum OtherApps {
    /// Many parts of macOS tap audio all the time, so of Apple's own only these count.
    private static let recorders = ["facetime", "avconference", "voicememos", "quicktimeplayer", "safari", "webkit"]
    private static let players = ["music", "podcasts", "tv", "quicktimeplayer", "safari", "webkit"]

    /// Names of apps in a call, or recording a voice message.
    static func recording() -> [String] {
        using(kAudioProcessPropertyIsRunningInput, apple: recorders).map(\.name)
    }

    /// Apps playing music or video. Leaves out alerts, and programs without an app, such as Claude's voice.
    static func playing() -> [AudioObjectID] {
        using(kAudioProcessPropertyIsRunningOutput, apple: players)
            .filter { !$0.name.hasPrefix("process ") }.map(\.id)
    }

    private static func using(_ direction: AudioObjectPropertySelector,
                              apple: [String]) -> [(id: AudioObjectID, name: String)] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        let objects: [AudioObjectID] = list(system, kAudioHardwarePropertyProcessObjectList)
        return objects.compactMap { object in
            let running: UInt32 = value(object, direction) ?? 0
            let pid: pid_t = value(object, kAudioProcessPropertyPID) ?? 0
            guard running != 0, pid != getpid() else { return nil }
            let name = text(object, kAudioProcessPropertyBundleID)
            let known = name.lowercased()
            let systemPart = known.hasPrefix("com.apple.") && !apple.contains { known.hasPrefix("com.apple.\($0)") }
            if systemPart || known == "local.claude-voice" { return nil }
            return (object, name.isEmpty ? "process \(pid)" : name)
        }
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    private static func list<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> [T] {
        var address = address(selector)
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
