import Foundation

/// Four questions of Claude Code only stand on its own screen: whether it may use some apps, whether it may take over the screen, and
/// once, whether you accept that it never asks, and whether you trust its folder.
/// They are read there, so that you can answer them with a yes or no like all others. Any other list is still yours to click.
struct ScreenQuestion: Equatable {
    let title: Phrase, detail: Phrase
    private(set) var names: [String] = []  // of the apps
    private(set) var folder: String?  // that it wants to be trusted
    /// It warns of nothing but files in that folder. It can also name servers and settings, and then a person has to read it.
    private(set) var isPlainFolder = false
    private let yes: String  // how the line for it begins
    /// The one about never asking.
    var isWarning: Bool { yes == "Yes, I accept" }
    private static let mark = "\u{276F}"

    init?(_ all: [String]) {
        guard let part = Self.part(all), let title = part.first else { return nil }
        if title.hasPrefix("Claude wants to use ") {  // "these apps", or the name of a single one
            let apps = part.filter { $0.hasPrefix("\u{25C9} ") }.map { String($0.dropFirst(2)) }
            guard !apps.isEmpty, part.contains(where: { $0.hasPrefix("Allow for this session") || $0.hasPrefix("\(Self.mark) Allow for this session") }) else { return nil }
            names = apps.map { $0.replacingOccurrences(of: #" \([^()]*\)$"#, with: "", options: .regularExpression) }
            let all: Phrase = names.count > 1 ? "\(names.dropLast().joined(separator: ", ")) and \(names.last!)" : Phrase(said: names[0])
            self.title = "use \(all)"
            (detail, yes) = (Phrase(said: (apps + part.filter { $0.hasPrefix("With full access") || $0.hasPrefix("This approval") }).joined(separator: "\n")), "Allow for this session")
        } else if title == "Take over the screen?", part.contains("Allow") || part.contains(Self.mark + " Allow") {
            (self.title, detail, yes) = ("take over the screen", "Then I use your mouse and keyboard until I am done", "Allow")
        } else if title.hasPrefix("WARNING:"), title.hasSuffix("Bypass Permissions mode"), part.contains(where: { $0.hasSuffix("Yes, I accept") }) {
            // In its own words, because you accept it and nobody else.
            let warning = part.dropFirst().prefix { !$0.hasPrefix("https:") && !$0.contains("No, exit") }.joined(separator: " ")
            (self.title, detail, yes) = ("never ask you again. Claude Code warns that this can be dangerous, and that you take the responsibility", Phrase(said: warning), "Yes, I accept")
        } else if title == "Trust this folder?", part.contains(where: { $0.hasSuffix("Yes, I trust this folder") }), let folder = part.first(where: { $0.hasPrefix("/") }) {
            self.folder = folder
            let rest = part.filter { $0 != title && $0 != folder && !$0.hasSuffix("No, exit") && !$0.hasSuffix("Yes, I trust this folder") }.joined(separator: " ")
            isPlainFolder = rest.range(of: #"^Files here can run code without asking\. Learn more: \S+( \S+)?$"#, options: .regularExpression) != nil
            (self.title, detail, yes) = ("trust its folder", Phrase(said: folder), "Yes, I trust this folder")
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
