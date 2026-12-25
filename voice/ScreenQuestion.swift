import Foundation

/// Two questions of Claude Code only stand on its own screen: whether it may use some apps, and whether it may take over the screen.
/// They are read there, so that you can answer them with a yes or no like all others. Any other list is still yours to click.
struct ScreenQuestion: Equatable {
    let title: String, detail: String
    private let yes: String  // how the line for it begins
    private static let mark = "\u{276F}"

    init?(_ all: [String]) {
        guard let part = Self.part(all), let title = part.first else { return nil }
        if title == "Claude wants to use these apps" {
            let apps = part.filter { $0.hasPrefix("\u{25C9} ") }.map { String($0.dropFirst(2)) }
            guard !apps.isEmpty, part.contains(where: { $0.hasPrefix("Allow for this session") || $0.hasPrefix("\(Self.mark) Allow for this session") }) else { return nil }
            let names = apps.map { $0.replacingOccurrences(of: #" \([^()]*\)$"#, with: "", options: .regularExpression) }
            self.title = "use " + (names.count > 1 ? names.dropLast().joined(separator: ", ") + " and " + names.last! : names[0])
            (detail, yes) = ((apps + part.filter { $0.hasPrefix("With full access") || $0.hasPrefix("This approval") }).joined(separator: "\n"), "Allow for this session")
        } else if title == "Take over the screen?", part.contains("Allow") || part.contains(Self.mark + " Allow") {
            (self.title, detail, yes) = ("take over the screen", "Then I use your mouse and keyboard until I am done", "Allow")
        } else { return nil }
    }

    /// Whether the mark stands in front of the yes, so that Return means it.
    func isOnYes(_ all: [String]) -> Bool { Self.part(all)?.contains { $0.hasPrefix("\(Self.mark) \(yes)") } ?? false }

    /// Below the last long line, down to where the keys are explained. Nothing that Claude wrote stands there, and below it at most the
    /// line of the call.
    private static func part(_ all: [String]) -> [String]? {
        let lines = all.map { $0.trimmingCharacters(in: .whitespaces) }
        guard let end = lines.lastIndex(where: { $0.hasPrefix("enter to confirm") }), lines[(end + 1)...].filter({ !$0.isEmpty }).count < 3,
              let start = lines[..<end].lastIndex(where: { $0.count > 20 && $0.allSatisfy { $0 == "\u{2500}" } }) else { return nil }
        return lines[(start + 1)..<end].filter { !$0.isEmpty }
    }
}
