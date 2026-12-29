import Foundation

/// A timer, an alarm or a reminder. at: a moment on the clock, so sleep and restarts do not move it.
struct Alarm: Codable, Equatable {
    let at: Date, name: String, made: Date
    var seconds: Double?  // how long it runs, when that is how it was set
    static let longest = 366 * Pause.day, late = 90.0

    /// As Claude says it: "5m pasta", "1h30m", "18:00 call mum" for the next time it is 6 in the evening, and "2027-01-31 09:00 dentist". What could
    /// mean something else is refused, because a wrong time would be set without a word: "1h30", "18h30", "18h", "6:00 pm", "18:00 tomorrow", "5m every day".
    init?(_ text: String, now: Date) {
        made = now
        let text = text.trimmingCharacters(in: .whitespaces)
        var rest = Substring(text), length = 0.0, last = Double.infinity
        if let clock = text.firstMatch(of: #/^([0-9]{4}-[0-9]{2}-[0-9]{2} +)?([0-9]{1,2}):([0-9]{2})( +.*)?$/#) {
            guard let hour = Int(clock.2), let minute = Int(clock.3), 0...23 ~= hour, 0...59 ~= minute else { return nil }
            if let day = clock.1 {
                let parts = day.split(whereSeparator: { "- ".contains($0) }).compactMap { Int($0) }
                let wanted = DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: hour, minute: minute)
                guard wanted.isValidDate(in: .current), let date = Calendar.current.date(from: wanted) else { return nil }
                at = date
            } else { at = Pause.next(hour, minute, after: now) }
            rest = clock.4 ?? ""
            guard clock.1 != nil || rest.firstMatch(of: Self.dayWords) == nil else { return nil }
        } else {
            while let part = rest.prefixMatch(of: Self.span) {
                let unit = part.2.lowercased().hasPrefix("h") ? 3_600.0 : part.2.lowercased().hasPrefix("m") ? 60 : 1
                guard unit < last else { break }  // "5m 3 minute eggs" is a name that begins with a number
                (length, last) = (length + Double(part.1)! * unit, unit)
                rest = rest[part.range.upperBound...]
                if part.0.last!.isLetter, rest.first?.isNumber == true, rest.prefixMatch(of: Self.span) == nil { return nil }
            }
            if length == 0, let minutes = Int(text), minutes < 1_000_000 { (length, rest) = (Double(minutes) * 60, "") }  // the same as for a pause
            guard length > 0, text.firstMatch(of: #/^([6-9]|1[0-9]|2[0-3]) ?h( |$)/#.ignoresCase()) == nil else { return nil }  // "18h" and "7h" are times in French
            (at, seconds) = (now + length, length)
        }
        name = String(rest.trimmingCharacters(in: .whitespaces).prefix(100))
        guard at > now, at <= now + Self.longest, name.prefixMatch(of: Self.unclear) == nil, name.isEmpty || !name.allSatisfy(\.isNumber) else { return nil }
    }
    private static let span = #/([0-9]{1,6}) ?(hours?|h|minutes?|min|m|seconds?|sec|s)(?![a-z])[ ,]*/#.ignoresCase()
    private static let dayWords = #/\b(today|tonight|tomorrow|every|daily|(mon|tues|wednes|thurs|fri|satur|sun)days?|weekdays?|aujourd.hui|demain|chaque|tou(s|tes) les|lundi|mardi|mercredi|jeudi|vendredi|samedi|dimanche)\b/#.ignoresCase()
    private static let unclear = #/([ap]\.?m\b|(and|et) [0-9]|(on )?(every|daily|weekdays|today|tonight|tomorrow|chaque|tou(s|tes) les|demain|aujourd.hui)\b)/#.ignoresCase()

    /// The same wish, handed on twice: just as long, or for the same time, and not for two different things. When in doubt it is another one: one too
    /// many is a small harm, and a lost one is not.
    func isSame(as other: Alarm) -> Bool {
        let isThen = seconds != nil && other.seconds != nil ? seconds == other.seconds : abs(at.timeIntervalSince(other.at)) < 90
        return isThen && (name.isEmpty || other.name.isEmpty || parts.isSubset(of: other.parts) || other.parts.isSubset(of: parts))
    }
    private var parts: Set<String> { Self.parts(name) }
    private static func parts(_ text: String) -> Set<String> { Set(text.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != ":" }.map(String.init)).subtracting(["the", "for", "a", "my", "to", "le", "la", "les", "pour", "timer", "alarm", "reminder", "minuteur"]) }

    /// How well it fits what somebody wants to end: 1 is its very name, then its length or its time, then words of it. nil: not at all.
    func fit(_ words: String, now: Date) -> Int? {
        let words = words.lowercased(), wanted = Self.parts(words), meant = Alarm(words, now: now)
        if words == title.lowercased() || !name.isEmpty && wanted == parts { return 1 }
        let isDay = words.prefixMatch(of: #/[0-9]{4}-/#) != nil
        if let meant, meant.seconds == nil ? meant.clock == clock && (!isDay || meant.stamp == stamp) : meant.seconds == seconds {
            if meant.parts.isEmpty { return meant.seconds == nil || name.isEmpty ? 2 : 3 }
            if meant.parts.isSubset(of: parts) { return 1 }
        }
        return !wanted.isEmpty && wanted.isSubset(of: parts.union([clock])) ? 4 : nil
    }

    /// The clock was set. What was to last five minutes still does, and six in the evening stays six.
    func moved(by seconds: Double) -> Alarm { self.seconds == nil ? self : Alarm(at: at + seconds, name: name, made: made + seconds, seconds: self.seconds) }
    private init(at: Date, name: String, made: Date, seconds: Double?) { (self.at, self.name, self.made, self.seconds) = (at, name, made, seconds) }

    /// To find it by: "18:00" or "09:05".
    var clock: String { let time = Calendar.current.dateComponents([.hour, .minute], from: at); return String(format: "%02d:%02d", time.hour ?? 0, time.minute ?? 0) }
    var stamp: String { let day = Calendar.current.dateComponents([.year, .month, .day], from: at); return String(format: "%04d-%02d-%02d ", day.year ?? 0, day.month ?? 0, day.day ?? 0) + clock }
    var title: String { name.isEmpty ? seconds.map { "timer for \(Self.length($0))" } ?? "alarm" : name }

    /// What you hear and see when it rings.
    func words(at now: Date) -> String {
        let words = name.isEmpty ? seconds.map { "Your timer for \(Self.length($0)) is over." } ?? "This is your alarm for \(Self.text(at, now: now))." : "It is time: \(name)."
        return now.timeIntervalSince(at) < Self.late ? words : "\(words) That was at \(Self.text(at, now: now)), and I can only tell you now."
    }

    static func length(_ seconds: Double) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide).locale(Locale(identifier: "en_US")))
    }

    /// Like "18:00", or "9:00 tomorrow", or with the date.
    static func text(_ date: Date, now: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened), days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: now), to: Calendar.current.startOfDay(for: date)).day ?? 0
        return switch days { case 0: time; case 1: time + " tomorrow"; case -1: time + " yesterday"; default: "\(time) on \(date.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "en_US"))))" }
    }
}
