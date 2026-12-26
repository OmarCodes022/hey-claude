import Foundation

/// How things are done in the apps of this Mac, as Claude found out himself: one line for each app. He gets them all when he starts, so
/// he does not look for the way again. Measured with stand-in apps: 6 seconds for a request instead of 14.
enum Ways {
    private static var file: URL { Settings.folder.appendingPathComponent("ways.json") }
    private static let most = 40, longest = 400

    /// A way with a picture of the screen makes macOS ask each time, so he looks for a better one.
    static var all: [String: String] { ((try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: file))) ?? [:]).filter { !needsPicture($0.value) } }
    static func needsPicture(_ way: String) -> Bool { way.range(of: #"screen ?shot|screencapture"#, options: [.regularExpression, .caseInsensitive]) != nil }

    /// "Notes: the steps" adds an app or replaces what was known about it. "Notes: forget" takes it out. Gives back what is wrong.
    static func learn(_ text: String) -> String? {
        let parts = text.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2, (1...40).contains(parts[0].count), !parts[1].isEmpty, parts[1].count <= longest, !text.contains("\n") else {
            return "the name of the app, a colon, and the steps in one line of at most \(longest) letters, or: forget"
        }
        var new = all.filter { $0.key.lowercased() != parts[0].lowercased() }
        if parts[1].lowercased() != "forget" {
            if needsPicture(parts[1]) { return "a way without a picture of the screen, because macOS asks them for each. Leave that part out" }
            guard new.count < most else { return "an app that is known already, because there are \(most). Forget one first" }
            new[parts[0]] = parts[1]
        }
        guard let data = try? JSONEncoder().encode(new), (try? data.write(to: file, options: .atomic)) != nil else { return "saved, but the folder of the app is locked" }
        return nil
    }
}
