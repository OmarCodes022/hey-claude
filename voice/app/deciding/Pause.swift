import Foundation

/// How long it hears nothing: some minutes, or until a time. Never much more than a day, so that nobody forgets it.
enum Pause: Equatable {
    case off, length(TimeInterval), until(Date)
    static let hour = 3_600.0, day = 86_400.0

    /// As Claude says it: "on" is an hour, a number is minutes, and "08:00" is the next time it is 8.
    init?(_ text: String) {
        if let isOn = ["on": true, "yes": true, "true": true, "off": false, "no": false, "false": false][text.lowercased()] {
            self = isOn ? .length(Self.hour) : .off
        } else if let minutes = Int(text), 1...1_440 ~= minutes {
            self = .length(Double(minutes) * 60)
        } else {
            let parts = text.split(separator: ":", omittingEmptySubsequences: false).map { $0.count <= 2 ? Int($0) : nil }
            guard parts.count == 2, let hour = parts[0], let minute = parts[1], 0...23 ~= hour, 0...59 ~= minute else { return nil }
            self = .until(Self.next(hour, minute))
        }
    }

    /// Counted from now, except for a time of the day.
    var end: Date? {
        switch self {
        case .off: nil
        case .length(let seconds): .now + seconds
        case .until(let date): date
        }
    }

    static func next(_ hour: Int, _ minute: Int, after now: Date = .now) -> Date {
        Calendar.current.nextDate(after: now, matching: DateComponents(hour: hour, minute: minute, second: 0), matchingPolicy: .nextTime) ?? now + Self.day
    }

    static func text(_ end: Date) -> String {
        end.formatted(date: .omitted, time: .shortened) + (Calendar.current.isDateInToday(end) ? "" : " tomorrow")
    }

    static func left(_ end: Date, at now: Date = .now) -> String {
        let minutes = max(1, Int((end.timeIntervalSince(now) / 60).rounded(.up)))
        return [minutes >= 60 ? "\(minutes / 60) h" : "", minutes % 60 > 0 ? "\(minutes % 60) min" : ""].filter { !$0.isEmpty }.joined(separator: " ")
    }
}
