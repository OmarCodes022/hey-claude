import CoreAudio
import Foundation

/// The speaker that is in use. This app never chooses one, it only adapts to it.
enum Speaker {
    /// What most apps play on.
    static var usual: AudioObjectID { OtherApps.value(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice) ?? 0 }

    /// What the call plays on, which can be another one.
    static var ofCall: AudioObjectID {
        for voice in OtherApps.voices() {
            let used: [AudioObjectID] = OtherApps.list(voice, kAudioProcessPropertyDevices, kAudioObjectPropertyScopeOutput)
            if let device = used.first { return device }
        }
        return usual
    }

    static func id(_ device: AudioObjectID) -> String? {
        let id = OtherApps.text(device, kAudioDevicePropertyDeviceUID)
        return id.isEmpty ? nil : id
    }

    /// Whether a call can listen while it talks there. A wireless speaker plays late, so the call takes its own voice for
    /// yours. Headphones and headsets have a microphone of their own, and are fine.
    static func canListen(_ device: AudioObjectID) -> Bool {
        let late = [kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE, kAudioDeviceTransportTypeAirPlay]
        let kind: UInt32 = OtherApps.value(device, kAudioDevicePropertyTransportType) ?? 0
        return !late.contains(kind) || hasMicrophone(device)
    }

    private static func hasMicrophone(_ device: AudioObjectID) -> Bool {
        let name = OtherApps.text(device, kAudioObjectPropertyName)
        let all: [AudioObjectID] = OtherApps.list(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDevices)
        return all.contains {
            let streams: [AudioStreamID] = OtherApps.list($0, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput)
            return !streams.isEmpty && OtherApps.text($0, kAudioObjectPropertyName) == name
        }
    }
}
