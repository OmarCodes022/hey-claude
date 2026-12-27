import Foundation

/// How things are done in the apps of this Mac, as Claude found out himself: one line for each app. He gets them all when he starts, so
/// he does not look for the way again. Measured with stand-in apps: 6 seconds for a request instead of 14.
enum Ways {
    private static var file: URL { Settings.folder.appendingPathComponent("ways.json") }
    private static let most = 40, longest = 400

    /// A way with a picture of the screen makes macOS ask each time, so he looks for a better one.
    static var all: [String: String] { ((try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: file))) ?? [:]).filter { !needsPicture($0.value) } }
    static func needsPicture(_ way: String) -> Bool { way.range(of: #"screen ?shot|screencapture"#, options: [.regularExpression, .caseInsensitive]) != nil }

    /// What our own tool has kept by itself: jobs that worked, without what was typed. Only what worked more than once, the most used first.
    static let recipes = Settings.folder.appendingPathComponent("recipes.json")
    private struct Recipe: Decodable { let name: String, job: String, worked: Int, last: Double }
    static var learned: [String] { learned(from: try? Data(contentsOf: recipes)) }
    static func learned(from data: Data?) -> [String] {
        let all = data.flatMap { try? JSONDecoder().decode([Recipe].self, from: $0) } ?? []
        return all.filter { $0.worked > 1 }.sorted { ($0.worked, $0.last) > ($1.worked, $1.last) }.prefix(12).map { "\($0.name): \($0.job)" }
    }

    /// The names of the apps in it, for whoever asks what is known.
    static var learnedApps: [String] { Set(learned.compactMap { $0.components(separatedBy: ": {").first }).sorted() }
    /// Taken out letter by letter as our tool has written it, which reads the file again before it adds something.
    static func forgetLearned(_ app: String, in file: URL = recipes) {
        guard let data = try? Data(contentsOf: file), let all = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return }
        let left = all.filter { ($0["name"] as? String)?.lowercased() != app.lowercased() }
        if left.count < all.count, let new = try? JSONSerialization.data(withJSONObject: left) { try? new.write(to: file, options: .atomic); try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path) }
    }

    /// "Notes: the steps" adds an app or replaces what was known about it. "Notes: forget" takes it out. Gives back what is wrong.
    static func learn(_ text: String) -> String? {
        let parts = text.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2, (1...40).contains(parts[0].count), !parts[1].isEmpty, parts[1].count <= longest, !text.contains("\n") else {
            return "the name of the app, a colon, and the steps in one line of at most \(longest) letters, or: forget"
        }
        var new = all.filter { $0.key.lowercased() != parts[0].lowercased() }
        if parts[1].lowercased() == "forget" { forgetLearned(parts[0]) } else {
            if needsPicture(parts[1]) { return "a way without a picture of the screen, because macOS asks them for each. Leave that part out" }
            guard new.count < most else { return "an app that is known already, because there are \(most). Forget one first" }
            new[parts[0]] = parts[1]
        }
        guard let data = try? JSONEncoder().encode(new), (try? data.write(to: file, options: .atomic)) != nil else { return "saved, but the folder of the app is locked" }
        return nil
    }
}
