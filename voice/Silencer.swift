import AVFoundation
import CoreAudio

/// Makes the voice of the call silent at once, while the call stays open. Claude itself has no key for that.
final class Silencer {
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var callback: AudioDeviceIOProcID?

    var isOn = false {
        didSet {
            guard isOn != oldValue else { return }
            if isOn { start() } else { stop() }
        }
    }

    private var triedAt = Date.distantPast
    /// When it was switched on before the call made a sound, there was nothing to silence yet.
    func follow() { if isOn, callback == nil, -triedAt.timeIntervalSinceNow > 0.3 { start() } }

    private func start() {
        triedAt = .now
        OtherApps.look()
        let voices = OtherApps.voices()
        guard !voices.isEmpty, let speaker = Speaker.id(Speaker.ofCall) else { return }
        let description = CATapDescription(stereoMixdownOfProcesses: voices)
        description.uuid = UUID()
        description.muteBehavior = .mutedWhenTapped  // so somebody has to listen to it, and we throw that away
        description.isPrivate = true
        guard AudioHardwareCreateProcessTap(description, &tap) == noErr else { return }
        let settings: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Claude Voice quiet",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: speaker,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: speaker]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]],
        ]
        guard AudioHardwareCreateAggregateDevice(settings as CFDictionary, &device) == noErr,
              AudioDeviceCreateIOProcIDWithBlock(&callback, device, nil, { _, _, _, _, _ in }) == noErr,
              AudioDeviceStart(device, callback) == noErr else { return stop() }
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
