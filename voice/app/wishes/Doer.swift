import AppKit
import AudioToolbox
import CoreAudio

/// Does a wish, and says whether it really came true. If not, Claude does it as always.
@MainActor
struct Doer {
    /// Whether something is to be heard from other apps right now.
    let isLoud: () -> Bool
    /// To whatever plays, in any app, like the keys of a headset. Another one in tests.
    static var player: (Command) -> Bool = { MediaRemote.send($0) }
    static var hears: (() -> Bool)?
    /// Without one, macOS could open its own music app for "play".
    static var hasPlayer: () -> Bool = { MediaRemote.hasPlayer }
    static var level: () -> Float? = { Volume.now }
    static var opens: (URL, NSWorkspace.OpenConfiguration) -> Void = { NSWorkspace.shared.openApplication(at: $0, configuration: $1, completionHandler: nil) }
    static var front: () -> String? = { NSWorkspace.shared.frontmostApplication?.bundleIdentifier }
    enum Command: UInt32 { case play = 0, pause = 1, next = 4 }

    /// tried: it was sent, and nothing shows whether it came true. A second time could undo it, so Claude looks first.
    enum Outcome { case done, tried, no }

    func fulfil(_ wish: Wish) async -> Outcome {
        switch wish {
        case .pause: guard isLoud(), Self.player(.pause) else { return .no }; return await soon(1.5) { !isLoud() } ? .done : .tried
        case .play: guard !isLoud(), Self.hasPlayer(), Self.player(.play) else { return .no }; return await soon(2.5, isLoud) ? .done : .tried
        case .next: return isLoud() && Self.player(.next) ? .done : .no
        case .louder: return await volume(Self.level().map { min(1, $0 + 0.12) }, isNew: Self.level() ?? 1 < 0.99)
        case .quieter: return await volume(Self.level().map { max(0, $0 - 0.12) }, isNew: Self.level() ?? 0 > 0.01)
        case .volume(let part): return await volume(Float(part) / 100)
        case .mute, .unmute: guard Volume.mute(wish == .mute) else { return .no }; return await soon(0.6) { Volume.isMuted == (wish == .mute) } ? .done : .tried
        case .open(let name): return await open(name)
        }
    }

    /// Some speakers take a moment until they say what they were set to.
    private func volume(_ part: Float?, isNew: Bool = true) async -> Outcome {
        guard let part, isNew, Volume.set(part) else { return .no }
        return await soon(0.6) { Self.level().map { abs($0 - part) < 0.05 } ?? false } ? .done : .tried
    }

    private func soon(_ most: Double, _ isSo: () -> Bool) async -> Bool {
        let end = Date.now + most
        while Date.now < end { if isSo() { return true }; try? await Task.sleep(for: .seconds(0.05)) }
        return isSo()
    }

    private func open(_ name: String) async -> Outcome {
        guard let url = Programs.url(name), let id = Bundle(url: url)?.bundleIdentifier else { return .no }
        let how = NSWorkspace.OpenConfiguration()
        how.activates = true
        Self.opens(url, how)  // not waited for: a big one can take long
        return await soon(4) { Self.front() == id } ? .done : .tried
    }
}

/// macOS knows who plays something. It has no public door for that, so if this one is ever closed, Claude does these too.
private enum MediaRemote {
    private typealias Send = @convention(c) (UInt32, CFDictionary?) -> Bool
    private static let door: Send? = {
        guard let library = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW), let send = dlsym(library, "MRMediaRemoteSendCommand") else { return nil }
        return unsafeBitCast(send, to: Send.self)
    }()
    static func send(_ command: Doer.Command) -> Bool { door?(command.rawValue, nil) ?? false }

    /// The app that played last is still there.
    static var hasPlayer: Bool {
        let path = Selector(("localNowPlayingPlayerPath")), id = Selector(("processIdentifier"))
        guard door != nil, let request = NSClassFromString("MRNowPlayingRequest") as? NSObject.Type, request.responds(to: path),
              let player = request.perform(path)?.takeUnretainedValue() as? NSObject, player.responds(to: Selector(("client"))),
              let app = player.value(forKey: "client") as? NSObject, app.responds(to: id), let pid = app.value(forKey: "processIdentifier") as? Int32, pid > 0 else { return false }
        return kill(pid, 0) == 0 || errno == EPERM
    }
}

/// Of the speaker that is chosen in macOS. Some, like many screens, have none.
enum Volume {
    private static var speaker: AudioObjectID { Speaker.usual }
    private static func address(_ what: AudioObjectPropertySelector) -> AudioObjectPropertyAddress { .init(mSelector: what, mScope: kAudioObjectPropertyScopeOutput, mElement: kAudioObjectPropertyElementMain) }

    static var isMuted: Bool { read(kAudioDevicePropertyMute, UInt32(0)) == 1 }
    static var now: Float? { read(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, Float(0)) }

    /// Whether it takes it. What it does with it shows a moment later.
    static func set(_ part: Float) -> Bool {
        guard write(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, part) else { return false }
        if part > 0 { _ = mute(false) }
        return true
    }
    static func mute(_ isOn: Bool) -> Bool { write(kAudioDevicePropertyMute, UInt32(isOn ? 1 : 0)) }

    private static func read<T: BitwiseCopyable>(_ what: AudioObjectPropertySelector, _ empty: T) -> T? {
        var address = address(what), value = empty, size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(speaker, &address, 0, nil, &size, &value) == noErr ? value : nil
    }
    private static func write<T: BitwiseCopyable>(_ what: AudioObjectPropertySelector, _ value: T) -> Bool {
        var address = address(what), value = value, canSet: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(speaker, &address, &canSet) == noErr, canSet.boolValue else { return false }
        return AudioObjectSetPropertyData(speaker, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value) == noErr
    }
}
