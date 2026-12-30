import Foundation

/// A sentence of the app for a person. In the code it is English, and so are the log and all that compares notes. It is shown in the language of the app:
/// with "{}" for each value, the English one is the key to the French one, see French. One that has none there stays English.
struct Phrase: ExpressibleByStringInterpolation, CustomStringConvertible, Equatable {
    /// The one of the settings, which look after it.
    nonisolated(unsafe) static var language = "en"

    /// Some values are written in another way in each language. mac: a name that macOS has for one of its own pages or buttons.
    indirect enum Value { case text(String), phrase(Phrase), mac(String), time(Date), day(Date, Locale), length(Double) }
    private let key: String, values: [Value], french: String?

    /// One that is not written here as a sentence, such as the name of a button.
    init(key: String, values: [Value] = []) { (self.key, self.values, french) = (key, values, nil) }
    init(stringLiteral text: String) { self.init(key: text) }
    /// Words of somebody else. french: what stands there instead.
    init(said words: String, french: String? = nil) { (key, values, self.french) = ("{}", [.text(words)], french ?? words) }

    var english: String { words("en") }
    var text: String { words(Self.language) }
    var description: String { english }
    var isEmpty: Bool { english.isEmpty }
    func contains(_ part: String) -> Bool { english.contains(part) }
    static func == (one: Phrase, other: Phrase) -> Bool { one.english == other.english }

    /// "{2}" is the second value, and "|" stands between one and more of them.
    private func words(_ language: String) -> String {
        if language == "fr", let french { return french }
        var form = language == "fr" ? French.all[key] ?? key : key, next = 0
        guard form.contains("{") else { return form }
        let all = values.map { Self.words($0, language) }
        let forms = form.split(separator: "|")
        if forms.count == 2 { form = String(forms[all.lazy.compactMap { Double($0) }.first.map { abs($0) < 2 } == true ? 0 : 1]) }
        return form.split(separator: "{", omittingEmptySubsequences: false).enumerated().map { index, part in
            guard index > 0, let end = part.firstIndex(of: "}") else { return String(part) }
            let at = Int(part[..<end]).map { $0 - 1 } ?? next
            next += 1
            return (all.indices.contains(at) ? all[at] : "") + part[part.index(after: end)...]
        }.joined()
    }

    private static func words(_ value: Value, _ language: String) -> String {
        let isFrench = language == "fr", french = Locale(identifier: "fr_FR")
        return switch value {
        case .text(let text): text
        case .phrase(let phrase): phrase.words(language)
        case .mac(let name): isFrench ? MacNames.name(name) : name
        case .time(let date): date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: isFrench ? french : english))
        case .day(let date, let locale): date.formatted(.dateTime.day().month(.wide).locale(isFrench ? french : locale))
        case .length(let seconds): Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide).locale(isFrench ? french : Locale(identifier: "en_US")))
        }
    }
    /// As it is on this Mac, but never French: macOS takes the language of the Mac for that, once the app has one of its texts in it.
    static let english = Locale.current.language.languageCode == .french ? Locale(identifier: "en_" + (Locale.current.region?.identifier ?? "US")) : .current
    /// For what macOS draws itself, such as a field for a time.
    static var locale: Locale { language == "fr" ? Locale(identifier: "fr_FR") : english }
}

extension Phrase {
    init(stringInterpolation parts: Parts) { self.init(key: parts.key, values: parts.values) }
    struct Parts: StringInterpolationProtocol {
        fileprivate var key = "", values: [Value] = []
        init(literalCapacity: Int, interpolationCount: Int) {}
        mutating func appendLiteral(_ text: String) { key += text }
        private mutating func add(_ value: Value) { key += "{}"; values.append(value) }
        /// Never for text that stands right here, because that is to be translated too.
        @_disfavoredOverload mutating func appendInterpolation(_ words: some StringProtocol) { add(.text(String(words))) }
        mutating func appendInterpolation(_ number: Int) { add(.text(String(number))) }
        mutating func appendInterpolation(_ phrase: Phrase) { add(.phrase(phrase)) }
        mutating func appendInterpolation(mac name: String) { add(.mac(name)) }
        mutating func appendInterpolation(time: Date) { add(.time(time)) }
        mutating func appendInterpolation(day: Date, _ locale: Locale = Phrase.english) { add(.day(day, locale)) }
        mutating func appendInterpolation(length seconds: Double) { add(.length(seconds)) }
    }
}

extension Sequence where Element == Phrase {
    func joined(by mark: Phrase) -> Phrase { reduce(nil) { all, one in all.map { "\($0)\(mark)\(one)" } ?? one } ?? "" }
}

/// The words for the screen, or for the voice of the Mac.
func shown(_ phrase: Phrase) -> String { phrase.text }
