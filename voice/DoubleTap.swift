import Carbon.HIToolbox
import CoreGraphics
import Foundation

/// Two short taps of Command, Option or Control, and nothing else. macOS has no shortcut for that, so somebody has to look at
/// the keys often. This part only knows states and times, so every case can be tested.
struct DoubleTap {
    enum Event: Equatable {
        case down(Int)  // the second tap has begun
        case up(Int, isShort: Bool)
        case spoiled(Int)  // it was the beginning of another shortcut, such as Command-C
    }
    static let longest = 0.4  // seconds from the first press to the second
    static let kinds = [cmdKey, optionKey, controlKey]

    private enum Stage {
        case blocked  // until everything is let go
        case free, first(Int, Double), between(Int, Double), second(Int, Double)
    }
    private var stage = Stage.blocked
    private var keys: UInt32 = 0

    /// modifiers: those that are down. keys: a number that changes with every other key and every click.
    mutating func look(_ modifiers: Int, keys new: UInt32, at now: Double) -> Event? {
        let isClean = new == keys
        keys = new
        switch stage {
        case .blocked:
            if modifiers == 0 { stage = .free }
        case .free:
            begin(modifiers, isClean, now)
        case .first(let kind, let since):
            if !isClean || now - since > Self.longest || modifiers != 0 && modifiers != kind { stage = modifiers == 0 ? .free : .blocked }
            else if modifiers == 0 { stage = .between(kind, since) }
        case .between(let kind, let since):
            if !isClean || now - since > Self.longest || modifiers != 0 && modifiers != kind {
                begin(modifiers, isClean, now)  // maybe the first tap of another try
            } else if modifiers == kind { stage = .second(kind, now); return .down(kind) }
        case .second(let kind, let since):
            let isEarly = now - since <= Self.longest
            if isEarly, !isClean || modifiers & ~kind != 0 { stage = modifiers == 0 ? .free : .blocked; return .spoiled(kind) }
            if modifiers & kind == 0 { stage = modifiers == 0 ? .free : .blocked; return .up(kind, isShort: isEarly) }
        }
        return nil
    }

    private mutating func begin(_ modifiers: Int, _ isClean: Bool, _ now: Double) {
        stage = modifiers == 0 ? .free : isClean && Self.kinds.contains(modifiers) ? .first(modifiers, now) : .blocked
    }
}

/// Looks at the keys, only while there is such a shortcut. Needs no permission: it sees which modifiers are down and how many
/// keys were pressed, but not which.
final class TapWatch {
    static let pause = 0.016  // seconds between two looks. A quick tap takes about 0.05
    nonisolated(unsafe) static var state: () -> (modifiers: Int, keys: UInt32) = read  // another one in tests

    private let queue = DispatchQueue(label: "double tap", qos: .userInteractive)
    private var timer: DispatchSourceTimer?
    private let onEvent: (DoubleTap.Event) -> Void
    init(_ onEvent: @escaping (DoubleTap.Event) -> Void) { self.onEvent = onEvent }

    var isOn = false {
        didSet {
            guard isOn != oldValue else { return }
            timer?.cancel()
            timer = nil
            guard isOn else { return }
            let new = DispatchSource.makeTimerSource(queue: queue)
            var tap = DoubleTap()  // a new one, so what was pressed before does not count
            new.schedule(deadline: .now(), repeating: Self.pause, leeway: .milliseconds(2))
            new.setEventHandler { [weak self] in
                let (modifiers, keys) = Self.state()
                guard let event = tap.look(modifiers, keys: keys, at: ProcessInfo.processInfo.systemUptime) else { return }
                DispatchQueue.main.async { if let self, self.isOn { self.onEvent(event) } }
            }
            new.resume()
            timer = new
        }
    }

    private static let flags: [(CGEventFlags, Int)] = [(.maskCommand, cmdKey), (.maskAlternate, optionKey), (.maskControl, controlKey), (.maskShift, shiftKey), (.maskSecondaryFn, kEventKeyModifierFnMask)]
    private static let others: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]

    private static func read() -> (modifiers: Int, keys: UInt32) {
        let now = CGEventSource.flagsState(.combinedSessionState)
        return (flags.reduce(0) { now.contains($1.0) ? $0 | $1.1 : $0 },
                others.reduce(0) { $0 &+ CGEventSource.counterForEventType(.combinedSessionState, eventType: $1) &+ CGEventSource.counterForEventType(.hidSystemState, eventType: $1) })
    }
}
