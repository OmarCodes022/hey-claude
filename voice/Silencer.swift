import AVFoundation
import CoreAudio

/// Makes sound of other programs silent at once, or much quieter, while they go on: the voice of the call, because Claude itself has no key for
/// that, and music or a video, so that you can talk over it.
final class Silencer {
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var callback: AudioDeviceIOProcID?
    private var silenced: [AudioObjectID] = []
    private let sources: () -> [AudioObjectID], speaker: () -> String?
    private let leaves: Float  // how much of it is still heard. 0: nothing
    /// Something is silent right now.
    var isWorking: Bool { callback != nil }

    init(of sources: @escaping () -> [AudioObjectID], on speaker: @escaping () -> String?, leaves: Float = 0) { (self.sources, self.speaker, self.leaves) = (sources, speaker, leaves) }

    var isOn = false {
        didSet {
            guard isOn != oldValue else { return }
            if isOn { start() } else { stop() }
        }
    }

    private var triedAt = Date.distantPast
    /// When it was switched on before there was a sound, there was nothing to silence yet. And another one can start later.
    func follow() {
        guard isOn, -triedAt.timeIntervalSinceNow > 0.3 else { return }
        if callback == nil { return start() }
        triedAt = .now
        let new = sources()
        if !Set(new).isSubset(of: silenced) { stop(); start() }
    }

    private func start() {
        triedAt = .now
        let voices = sources()
        guard !voices.isEmpty, let speaker = speaker() else { return }
        silenced = voices
        let description = CATapDescription(stereoMixdownOfProcesses: voices)
        description.uuid = UUID()
        description.muteBehavior = .mutedWhenTapped  // so somebody has to listen to it. We throw that away, or play a small part of it
        description.isPrivate = true
        guard AudioHardwareCreateProcessTap(description, &tap) == noErr else { return }
        let settings: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Hey Claude quiet",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: speaker,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: speaker]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]],
        ]
        guard AudioHardwareCreateAggregateDevice(settings as CFDictionary, &device) == noErr,
              AudioDeviceCreateIOProcIDWithBlock(&callback, device, nil, Self.play(leaves)) == noErr,
              AudioDeviceStart(device, callback) == noErr else { return stop() }
    }

    /// Gives a part of what it hears back to the speaker. It fades there from full, so that it does not jump.
    private static func play(_ level: Float) -> AudioDeviceIOBlock {
        var now: Float = 1
        return { _, input, _, output, _ in
            guard level > 0 else { return }
            let from = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)), to = UnsafeMutableAudioBufferListPointer(output)
            guard let source = from.last, let sound = source.mData?.assumingMemoryBound(to: Float.self) else { return }
            let channels = max(1, Int(source.mNumberChannels)), frames = Int(source.mDataByteSize) / 4 / channels, start = now
            for (index, buffer) in to.enumerated() {
                guard let out = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                let wide = max(1, Int(buffer.mNumberChannels)), count = min(frames, Int(buffer.mDataByteSize) / 4 / wide)
                for frame in 0..<count {
                    let part = max(level, start - Float(frame) * 0.00006)  // about a third of a second
                    for channel in 0..<wide { out[frame * wide + channel] = sound[frame * channels + min(channel + index, channels - 1)] * part }
                }
            }
            now = max(level, start - Float(frames) * 0.00006)
        }
    }

    private func stop() {
        if let callback {
            AudioDeviceStop(device, callback)
            AudioDeviceDestroyIOProcID(device, callback)
        }
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device) }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        (callback, device, tap) = (nil, AudioObjectID(kAudioObjectUnknown), AudioObjectID(kAudioObjectUnknown))
    }
}
