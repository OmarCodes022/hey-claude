/// Both "tu" and "vous". "C'est bon" is a yes here, and never a dismiss.
extension Words {
    static let french = Words(
        locale: "fr-FR",
        yes: ["oui", "mais oui", "ouais", "ouaip", "ouep", "si", "d'accord", "c'est d'accord", "d'ac", "entendu", "vas-y", "vas y", "allez-y", "allez y", "allez", "tu peux", "vous pouvez", "tu peux y aller", "vous pouvez y aller",
              "tu peux le faire", "vous pouvez le faire", "fais-le", "fais le", "faites-le", "faites le", "fais \u{E7}a", "faites \u{E7}a", "bien s\u{FB}r", "bien sur", "bien entendu", "\u{E9}videmment", "certainement",
              "absolument", "tout \u{E0} fait", "carr\u{E9}ment", "volontiers", "avec plaisir", "je veux bien", "c'est bon", "c'est \u{E7}a", "c'est parfait", "parfait", "exact", "exactement", "voil\u{E0}",
              "\u{E7}a marche", "\u{E7}a roule", "\u{E7}a me va", "\u{E7}a va", "autorise", "autorise-le", "autorisez", "autoris\u{E9}", "je t'autorise", "je vous autorise", "j'autorise", "accepte", "acceptez", "j'accepte",
              "je t'en prie", "je vous en prie", "pas de probl\u{E8}me", "pas de souci", "pas de soucis", "aucun probl\u{E8}me", "aucun souci", "y a pas de probl\u{E8}me", "y a pas de souci", "il n'y a pas de probl\u{E8}me",
              "sans probl\u{E8}me", "\u{E7}a me d\u{E9}range pas", "\u{E7}a ne me d\u{E9}range pas"],
        no: ["non", "nan", "pas", "jamais", "aucunement", "arr\u{EA}te", "arr\u{EA}tez", "annule", "annulez", "refuse", "refusez", "je refuse", "attends", "attend", "attendez", "hors de question", "laisse tomber", "laissez tomber",
             "laisse", "laissez", "oublie", "oubliez", "n\u{E9}gatif", "plus tard", "une seconde", "une minute", "un instant", "rien", "surtout pas", "\u{E7}a ira", "touche \u{E0} rien"],
        dismiss: ["laisse", "laissez", "tais-toi", "tais toi", "taisez-vous", "taisez vous", "silence", "chut", "la ferme", "ferme-la", "ferme la", "ta gueule",
                  "arr\u{EA}te de parler", "arr\u{EA}tez de parler", "arr\u{EA}te d'\u{E9}couter", "arr\u{EA}tez d'\u{E9}couter", "c'est tout", "ce sera tout", "\u{E7}a sera tout", "rien", "non rien",
                  "\u{E7}a suffit", "laisse-moi tranquille", "laissez-moi tranquille", "pas toi", "pas vous", "je te parle pas", "je ne te parle pas", "je te parlais pas", "je ne te parlais pas", "je parlais pas \u{E0} toi",
                  "je ne parlais pas \u{E0} toi", "c'est pas \u{E0} toi que je parle"],
        takeBack: ["annule", "annulez", "annuler", "laisse tomber", "laissez tomber", "oublie", "oubliez", "oublie \u{E7}a", "oubliez \u{E7}a"],
        stop: ["arr\u{EA}te", "arr\u{EA}tez", "arrete", "arr\u{EA}te-toi", "arr\u{EA}te toi", "arr\u{EA}tez-vous", "arr\u{EA}te \u{E7}a", "arr\u{EA}tez \u{E7}a", "arr\u{EA}te tout de suite", "arr\u{EA}te \u{E7}a tout de suite", "stoppe", 
               "arr\u{EA}te de travailler", "arr\u{EA}tez de travailler", "arr\u{EA}te le travail", "arr\u{EA}tez le travail"],
        stopAll: ["arr\u{EA}te tout", "arr\u{EA}tez tout", "stop tout", "stoppe tout", "annule tout", "annulez tout"],
        polite: ["s'il te pla\u{EE}t", "s'il vous pla\u{EE}t", "s'te pla\u{EE}t", "merci", "merci beaucoup", "alors", "bon", "eh bien", "euh", "ben", "bah", "h\u{E9}", "eh", "ah", "et", "c'est", "maintenant"],
        fillers: ["non", "ouais", "te"],
        unclear: ["c'est bon merci", "si", "\u{E7}a va", "\u{E7}a va merci", "voil\u{E0}", "allez"],
        expected: ["oui", "non", "vas-y", "pas maintenant"], also: english)
}
