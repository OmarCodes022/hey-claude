import Accelerate
import AVFoundation
import CoreAudio

/// Follows what other apps are playing, to tell whether the microphone hears a person or the Mac's own speaker.
/// It only listens along: the sound itself stays as it is, and nothing is kept.
final class Playback {
    private static let history = 3.0  // seconds
    private static let latest = 150  // how late a wireless speaker can be, in steps of 0.01 seconds
    private static let alike: Float = 0.5

    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var callback: AudioDeviceIOProcID?
    private var apps: [AudioObjectID] = [], hasFailed = false, triedAt = Date.distantPast
    private var speaker = ""
    private let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: WakeNet.rate, channels: 1, interleaved: false)!
    private let queue = DispatchQueue(label: "playback")
    private let lock = NSLock()
    private var played: [Float] = [], playedAt = Date.distantPast
    private let sources: () -> [AudioObjectID]
    var onSound: (AVAudioPCMBuffer) -> Void = { _ in }
    /// Takes it out of what the microphone hears.
    let echo = EchoRemover()
    private let removes: Bool

    init(of sources: @escaping () -> [AudioObjectID] = OtherApps.playing, removes: Bool = false) { (self.sources, self.removes) = (sources, removes) }

    /// Listens to this app's own silence for a moment, because that is when macOS asks if it may.
    static func ask(heard: @escaping () -> Void = {}) {
        let one = Playback(of: { OtherApps.own().map { [$0] } ?? [] })
        one.onSound = { if vDSP.maximumMagnitude(UnsafeBufferPointer(start: $0.floatChannelData![0], count: Int($0.frameLength))) > 0.001 { heard() } }
        one.follow()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { one.stop() }
    }

    /// Call this now and then: apps start and stop playing, and the speaker can change.
    func follow() {
        let playing = sources().sorted(), speaker = Speaker.id(Speaker.usual) ?? ""
        let isLost = hasFailed && -triedAt.timeIntervalSinceNow > 5
        guard playing != apps || speaker != self.speaker || isLost else { return }
        stop()
        (apps, self.speaker, hasFailed, triedAt) = (playing, speaker, false, .now)
        if !playing.isEmpty, !speaker.isEmpty, !start() { stop(); hasFailed = true }  // tried again a bit later
    }

    /// What began while macOS did not allow it stays silent for good, so it has to begin again.
    func beginAgain() { stop(); (apps, speaker) = ([], "") }

    /// The last part of it, or nothing while it is quiet.
    func latest(_ count: Int) -> [Float]? {
        lock.lock()
        defer { lock.unlock() }
        guard played.count >= count, vDSP.maximumMagnitude(played.suffix(count)) > 0.001 else { return nil }
        return Array(played.suffix(count))
    }

    /// Something is to be heard right now. When an app stops, no more sound comes at all, and the last of it would look as if it went on.
    var isLoud: Bool {
        lock.lock()
        defer { lock.unlock() }
        return -playedAt.timeIntervalSinceNow < 0.25 && vDSP.maximumMagnitude(played.suffix(3_200)) > 0.001
    }

    /// Whether the name is in what was played in the last seconds. Then it was a song or a video that said it, and not you.
    func says(_ isName: ([Float]) -> Bool) -> Bool {
        lock.lock()
        let sound = played
        lock.unlock()
        return stride(from: sound.count, through: Ear.samples, by: -2_560).contains { isName(Array(sound[($0 - Ear.samples)..<$0])) }
    }

    /// Something goes on playing, and it was not only a short sound.
    var isPlaying: Bool {
        lock.lock()
        defer { lock.unlock() }
        let second = Int(WakeNet.rate)
        return played.count >= 3 * second && (0..<3).allSatisfy { vDSP.maximumMagnitude(played[$0 * second..<($0 + 1) * second]) > 0.001 }
    }

    /// How much this second of the microphone is like something that was just played, up to 1.
    func likeness(of heard: [Float]) -> Float {
        lock.lock()
        let sound = played
        lock.unlock()
        guard sound.count >= WakeNet.samples, vDSP.maximumMagnitude(sound) > 0.001 else { return 0 }
        let steps = (sound.count - 400) / 160 + 1
        let mine = Self.shape(WakeNet.spectrum(heard, frames: WakeNet.frames)[...])
        let all = WakeNet.spectrum(sound, frames: steps)
        var best: Float = 0
        for late in 0...min(Self.latest, steps - WakeNet.frames) {
            let start = (steps - WakeNet.frames - late) * WakeNet.bands
            best = max(best, vDSP.dot(mine, Self.shape(all[start..<start + WakeNet.frames * WakeNet.bands])))
        }
        return best
    }

    func isSource(of heard: [Float]) -> Bool { likeness(of: heard) > Self.alike }

    /// The same for an answer, from its likeness at a few moments around its end.
    static func isSource(_ likeness: [Float]) -> Bool { !likeness.isEmpty && likeness.reduce(0, +) / Float(likeness.count) > alike }

    /// Only how the sound changes over time counts, since every speaker and room colors it.
    private static func shape(_ spectrum: ArraySlice<Float>) -> [Float] {
        var values = Array(spectrum)
        for band in 0..<WakeNet.bands {
            var mean: Float = 0
            values.withUnsafeMutableBufferPointer { pointer in
                let start = pointer.baseAddress! + band
                vDSP_meanv(start, WakeNet.bands, &mean, vDSP_Length(WakeNet.frames))
                mean = -mean
                vDSP_vsadd(start, WakeNet.bands, &mean, start, WakeNet.bands, vDSP_Length(WakeNet.frames))
            }
        }
        let size = sqrt(vDSP.sumOfSquares(values))
        return size > 0 ? vDSP.divide(values, size) : values
    }

    private func start() -> Bool {
        let description = CATapDescription(stereoMixdownOfProcesses: apps)
        description.uuid = UUID()
        description.muteBehavior = .unmuted
        description.isPrivate = true
        guard AudioHardwareCreateProcessTap(description, &tap) == noErr else { return false }
        let settings: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Hey Claude listening along",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: speaker,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: speaker]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString,
                                               kAudioSubTapDriftCompensationKey: true]],
        ]
        guard AudioHardwareCreateAggregateDevice(settings as CFDictionary, &device) == noErr else { return false }
        let rate: Float64 = OtherApps.value(device, kAudioDevicePropertyNominalSampleRate) ?? 48_000
        guard let source = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false)
        else { return false }
        guard let converter = AVAudioConverter(from: source, to: format), let other = AVAudioConverter(from: source, to: format) else { return false }
        let status = AudioDeviceCreateIOProcIDWithBlock(&callback, device, queue) { [weak self] _, input, _, _, _ in
            self?.take(input, source, converter, other)
        }
        return status == noErr && AudioDeviceStart(device, callback) == noErr
    }

    private func take(_ input: UnsafePointer<AudioBufferList>, _ source: AVAudioFormat, _ converter: AVAudioConverter, _ other: AVAudioConverter) {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard let last = buffers.last, let from = last.mData?.assumingMemoryBound(to: Float.self) else { return }
        let channels = max(1, Int(last.mNumberChannels)), frames = Int(last.mDataByteSize) / 4 / channels
        /// Both sides together, or half of the difference between them.
        func mix(_ sign: Float, _ converter: AVAudioConverter) -> AVAudioPCMBuffer? {
            guard frames > 0, let mono = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: AVAudioFrameCount(frames)) else { return nil }
            mono.frameLength = AVAudioFrameCount(frames)
            for frame in 0..<frames {
                let left = from[frame * channels], right = channels > 1 ? from[frame * channels + 1] : left
                mono.floatChannelData![0][frame] = (left + sign * right) / 2
            }
            return Microphone.convert(mono, with: converter, to: format)
        }
        guard let small = mix(1, converter) else { return }
        onSound(small)
        let new = UnsafeBufferPointer(start: small.floatChannelData![0], count: Int(small.frameLength))
        if removes { echo.play(new, side: mix(-1, other).map { Array(UnsafeBufferPointer(start: $0.floatChannelData![0], count: Int($0.frameLength))) }) }
        lock.lock()
        played += new
        playedAt = .now
        played.removeFirst(max(0, played.count - Int(Self.history * WakeNet.rate)))
        lock.unlock()
    }

    private func stop() {
        if let callback {
            AudioDeviceStop(device, callback)
            AudioDeviceDestroyIOProcID(device, callback)
        }
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device) }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        callback = nil
        (device, tap) = (AudioObjectID(kAudioObjectUnknown), AudioObjectID(kAudioObjectUnknown))
        lock.lock()
        played = []
        lock.unlock()
        echo.reset()
    }
}
