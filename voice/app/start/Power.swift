import CoreAudio
import IOKit.ps

/// Listening keeps a Mac awake. On the charger that is wanted: it has to hear its name. On battery it would run until it is empty, so
/// there the Mac may fall asleep as always, unless something is going on.
enum Power {
    static var isOnBattery: Bool {
        IOPSGetProvidingPowerSourceType(IOPSCopyPowerSourcesInfo().takeRetainedValue()).takeUnretainedValue() as String == kIOPSBatteryPowerValue
    }

    private static var maySleep = false
    static func allowSleep(_ new: Bool) {
        guard new != maySleep else { return }
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertySleepingIsAllowed, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain), value: UInt32 = new ? 1 : 0
        if AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, 4, &value) == noErr { maySleep = new }
    }
}
