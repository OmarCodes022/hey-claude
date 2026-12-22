import AudioToolbox
import CoreAudio
import Foundation

/// Turns down whatever apps are playing, such as music or a video, while you or Claude talk.
/// macOS hands us their sound and mutes the original, and we play it back more quietly on the same speaker.
final class Ducker {
    private static let quiet: Float = 0.2
    private static let fade: Float = 0.25  // seconds

    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var callback: AudioDeviceIOProcID?
    private let sound = Sound()
    private let work = DispatchQueue(label: "ducker")
    private var wanted = false

    /// Shared with the audio thread. Single floats, so no locking is needed.
    private final class Sound {
        var gain: Float = 1
        var target: Float = 1
        var step: Float = 0
        var peak: Float = 0
    }

    func setQuiet(_ on: Bool) {
        work.async {
            guard on != self.wanted else { return }
            self.wanted = on
            if on {
                if self.callback == nil, !self.start() { return self.stop() }
                self.sound.target = Self.quiet
                self.work.asyncAfter(deadline: .now() + 1) { self.checkSound() }
            } else {
                self.sound.target = 1
                self.work.asyncAfter(deadline: .now() + Double(Self.fade) + 0.15) { if !self.wanted { self.stop() } }
            }
        }
    }

    func stopNow() { work.sync { stop() } }

    /// Without permission macOS gives silence, which would mute the music. Then it is better to do nothing.
    private func checkSound() {
        if wanted, callback != nil, sound.peak == 0 { stop() }
    }

    private func start() -> Bool {
        let apps = OtherApps.playing()
        guard !apps.isEmpty, let speaker = Self.defaultSpeaker() else { return false }
        let description = CATapDescription(stereoMixdownOfProcesses: apps)
        description.uuid = UUID()
        description.muteBehavior = .mutedWhenTapped
        description.isPrivate = true
        guard AudioHardwareCreateProcessTap(description, &tap) == noErr else { return false }
        let settings: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Claude Voice",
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
        sound.gain = 1
        sound.peak = 0
        sound.step = (1 - Self.quiet) / (Self.fade * Float(rate))
        let sound = self.sound
        let status = AudioDeviceCreateIOProcIDWithBlock(&callback, device, nil) { _, input, _, output, _ in
            Self.play(input, into: output, sound)
        }
        guard status == noErr else { return false }
        return AudioDeviceStart(device, callback) == noErr
    }

    /// Runs on the audio thread: copies the music across while moving towards the wanted volume.
    private static func play(_ input: UnsafePointer<AudioBufferList>,
                             into output: UnsafeMutablePointer<AudioBufferList>, _ sound: Sound) {
        let sources = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        let targets = UnsafeMutableAudioBufferListPointer(output)
        // The tap comes last, after any inputs of the speaker itself.
        guard let source = sources.last, let from = source.mData?.assumingMemoryBound(to: Float.self) else { return }
        let sourceChannels = max(1, Int(source.mNumberChannels))
        let frames = Int(source.mDataByteSize) / 4 / sourceChannels
        var gain = sound.gain
        for frame in 0..<frames {
            gain = gain < sound.target ? min(sound.target, gain + sound.step) : max(sound.target, gain - sound.step)
            var channel = 0
            for target in targets {
                guard let to = target.mData?.assumingMemoryBound(to: Float.self) else { continue }
                let count = Int(target.mNumberChannels)
                guard frame < Int(target.mDataByteSize) / 4 / max(1, count) else { continue }
                for offset in 0..<count {
                    let sample = channel < 2 ? from[frame * sourceChannels + min(channel, sourceChannels - 1)] : 0
                    to[frame * count + offset] = sample * gain
                    sound.peak = max(sound.peak, abs(sample))
                    channel += 1
                }
            }
        }
        sound.gain = gain
    }

    private func stop() {
        if let callback {
            AudioDeviceStop(device, callback)
            AudioDeviceDestroyIOProcID(device, callback)
        }
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device) }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        callback = nil
        device = AudioObjectID(kAudioObjectUnknown)
        tap = AudioObjectID(kAudioObjectUnknown)
    }

    private static func defaultSpeaker() -> String? {
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard let speaker: AudioObjectID = OtherApps.value(system, kAudioHardwarePropertyDefaultOutputDevice)
        else { return nil }
        let uid = OtherApps.text(speaker, kAudioDevicePropertyDeviceUID)
        return uid.isEmpty ? nil : uid
    }
}
