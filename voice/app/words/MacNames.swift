import Foundation

/// What macOS calls its own pages and buttons. They are in the language of the Mac, and the app can speak another one. So nobody is sent to look for a
/// word that is not there: macOS has them all in its own files.
enum MacNames {
    nonisolated(unsafe) static var languages = Locale.preferredLanguages  // others in tests
    /// The first one of the Mac, like "fr".
    static var first: String { languages.first.map { String($0.prefix(2)) } ?? "en" }

    private static let files = ["/System/Library/PrivateFrameworks/TCC.framework/Resources/Localizable.loctable",  // its questions, and then its lists
                                "/System/Library/ExtensionKit/Extensions/SecurityPrivacyExtension.appex/Contents/Resources/Localizable.loctable",
                                "/System/Applications/System Settings.app/Contents/Resources/InfoPlist.loctable"]
    private static let tables = files.map { (NSDictionary(contentsOfFile: $0) as? [String: Any] ?? [:]).compactMapValues { $0 as? [String: Any] } }
    nonisolated(unsafe) private static var known: [String: String] = [:]

    /// The English one when macOS does not say.
    static func name(_ english: String) -> String {
        guard first != "en" else { return english }
        let place = "\(languages.first ?? "") \(english)"
        if let name = known[place] { return name }
        let names = tables.lazy.compactMap { table -> String? in
            guard let mine = Bundle.preferredLocalizations(from: Array(table.keys), forPreferences: languages).first.flatMap({ table[$0] }) else { return nil }
            let keys = table["en"]?.filter { $0.value as? String == english }.keys.sorted() ?? (english == "System Settings" ? ["CFBundleDisplayName"] : [])
            return keys.lazy.compactMap { mine[$0] as? String }.first
        }
        known[place] = names.first ?? english
        return known[place]!
    }
}
