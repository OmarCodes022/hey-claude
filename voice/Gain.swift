import AVFoundation

/// Turns a quiet or far voice up to a normal level, so nobody has to raise their voice.
final class Gain {
    private static let target: Float = 0.5  // peaks end up around here
    private static let most: Float = 20
    private static let memory = 4.0  // seconds until a loud moment is mostly forgotten

    private var peak: Float = 0.05

    func apply(to buffer: AVAudioPCMBuffer) {
        guard let channels = buffer.floatChannelData, buffer.frameLength > 0 else { return }
        let count = Int(buffer.frameLength)
        let loudest = (0..<count).reduce(Float(0)) { max($0, abs(channels[0][$1])) }
        let seconds = Double(count) / buffer.format.sampleRate
        peak = max(loudest, peak * Float(exp(-seconds / Self.memory)))
        let gain = min(Self.most, max(1, Self.target / max(peak, 0.001)))
        guard gain > 1 else { return }
        for channel in 0..<Int(buffer.format.channelCount) {
            for index in 0..<count { channels[channel][index] = max(-1, min(1, channels[channel][index] * gain)) }
        }
    }
}
