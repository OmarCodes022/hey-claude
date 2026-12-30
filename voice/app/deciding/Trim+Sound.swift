import AVFoundation

extension Controller {
    func trimSound(_ sound: AVAudioPCMBuffer) {
        guard trim.isOn, let all = sound.floatChannelData?[0] else { return }
        trim.hear(UnsafeBufferPointer(start: all, count: Int(sound.frameLength)).reduce(0) { max($0, abs($1)) }, at: now)
        if trim.isMuted, !silencer.isOn { silencer.isOn = true; silencer.follow() }  // at once, and not with the next look
    }
}
