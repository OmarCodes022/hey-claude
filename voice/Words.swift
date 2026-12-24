/// The words that mean something to the app itself, in one language. English always works too.
struct Words {
    let locale: String
    let yes: Set<String>, no: Set<String>, dismiss: Set<String>, stop: Set<String>, fillers: Set<String>
    let polite: Set<String>  // may stand next to a yes
    let expected: [String]  // for the dictation, when it waits for a yes or no

    nonisolated(unsafe) static var now = english
    static let all: [(code: String, name: String, english: String, words: Words)] = [("en", "English", "English", english), ("fr", "Fran\u{E7}ais", "French", french)]
    /// As Claude calls it.
    static func name(_ code: String) -> String { all.first { $0.code == code }?.english ?? "English" }
    static func of(_ code: String) -> Words { all.first { $0.code == code }?.words ?? english }

    static let english = Words(
        locale: "en-US",
        yes: ["yes", "yeah", "yep", "yup", "sure", "okay", "ok", "fine", "allow", "allow it", "go ahead", "do it",
              "approve", "that's fine", "it's fine", "of course", "absolutely", "yes you can", "yes you may", "do that", "allow that", "i allow it", "i allow that", "sounds good"],
        no: ["no", "nope", "nah", "not", "don't", "dont", "never", "stop", "cancel", "deny", "refuse", "wait", "hold"],
        dismiss: ["cancel", "dismiss", "dismissed", "youre dismissed", "never mind", "nevermind", "forget it", "quiet", "be quiet", "shut up", "shush", "hush",
                  "stop talking", "stop listening", "not you", "wasnt talking to you", "i wasnt talking to you", "thats all"],
        stop: ["stop", "stop it", "stop that", "stop everything", "stop working", "stop all", "stop the job", "stop the work",
               "cancel everything", "cancel the job", "abort"],
        fillers: ["claude", "hey", "please", "okay", "ok", "um", "uh", "oh", "no", "yeah", "just", "now", "the", "fuck"],
        polite: ["claude", "please", "um", "uh", "oh", "hey", "well", "just", "now", "then", "thanks", "so"],
        expected: ["yes", "no", "go ahead", "not now"])

    /// Written the way the checks see them: without hyphens, and for dismiss and stop without apostrophes.
    private static let french = Words(
        locale: "fr-FR",
        yes: english.yes.union(["oui", "ouais", "daccord", "d'accord", "vasy", "vas y", "allezy", "bien s\u{FB}r", "c'est bon", "parfait",
                                "autorise", "accepte", "\u{E7}a marche"]),
        no: english.no.union(["non", "nan", "pas", "jamais", "arr\u{EA}te", "annule", "attends", "attend", "attendez"]),
        dismiss: english.dismiss.union(["annule", "laisse tomber", "taistoi", "tais toi", "silence", "chut", "cest tout", "oublie", "cest bon", "pas toi",
                                        "je ne te parle pas", "je te parle pas"]),
        stop: english.stop.union(["arr\u{EA}te", "arr\u{EA}te tout", "arr\u{EA}te \u{E7}a", "stop tout", "annule tout", "arr\u{EA}te de travailler"]),
        fillers: english.fillers.union(["h\u{E9}", "euh", "bon", "sil", "te", "pla\u{EE}t", "alors", "maintenant", "non", "ouais"]),
        polite: english.polite.union(["merci", "alors", "bon", "euh", "ben", "bah", "s'il", "te", "pla\u{EE}t", "vous", "tu", "peux", "h\u{E9}", "et", "c'est", "maintenant"]),
        expected: ["oui", "non", "vas-y", "pas maintenant"])
}
