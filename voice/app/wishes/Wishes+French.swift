extension Wishes.Table {
    /// Without accents, as they are compared.
    static let french = Self(
        music: ["musique", "chanson"], articles: ["", "la", "le", "les", "ma", "mon", "mes"],
        numbers: ["zero": 0, "cinq": 5, "dix": 10, "quinze": 15, "vingt": 20, "trente": 30, "quarante": 40, "cinquante": 50, "soixante": 60, "cent": 100],
        before: ["claude", "hey", "ok", "okay", "bon", "alors", "dis", "maintenant", "oui", "tu peux", "peux tu", "est ce que tu peux", "tu pourrais", "pourrais tu", "vas y"],
        after: ["s il te plait", "s il vous plait", "stp", "merci", "maintenant", "claude", "un peu", "un petit peu", "une seconde", "deux secondes", "tout de suite"],
        says: [
            (.pause, ["pause", "arrete *", "arreter *", "coupe la musique", "couper la musique", "mets en pause", "mettre en pause", "mets * en pause", "mettre * en pause", "stoppe *", "mets le morceau en pause"]),
            (.play, ["mets la musique", "mettre la musique", "mets de la musique", "mettre de la musique", "joue de la musique", "jouer de la musique", "lance la musique", "lancer la musique", "relance *", "remets la musique", "remettre la musique", "remets de la musique", "remettre de la musique", "reprends *", "reprendre *", "continue *"]),
            (.next, ["suivant", "suivante", "chanson suivante", "la chanson suivante", "musique suivante", "la musique suivante", "morceau suivant", "le morceau suivant", "titre suivant", "passe a la chanson suivante", "passer a la chanson suivante", "passe a la suivante", "passer a la suivante", "passe cette chanson", "change la musique", "change la chanson", "change de musique", "change de chanson", "changer de musique", "changer de chanson"]),
            (.louder, ["plus fort", "mets plus fort", "monte le son", "monter le son", "augmente le son", "augmenter le son", "monte le volume", "monter le volume", "augmente le volume", "augmenter le volume", "monte un peu le son", "monte un peu le volume", "monte la musique"]),
            (.quieter, ["moins fort", "mets moins fort", "baisse le son", "baisser le son", "baisse le volume", "baisser le volume", "baisse la musique", "baisser la musique", "diminue le son", "diminuer le son", "baisse un peu le son", "baisse un peu le volume", "baisse un peu la musique"]),
            (.mute, ["coupe le son", "couper le son"]),
            (.unmute, ["remets le son", "remettre le son", "reactive le son", "rallume le son"])],
        levels: ["volume #", "volume a #", "le volume a #", "mets le volume a #", "mettre le volume a #", "mets le son a #", "mettre le son a #", "monte le son a #", "baisse le son a #"],
        opens: ["ouvre", "ouvre moi", "ouvrir", "lance", "lancer"],
        unclear: ["suivant", "suivante", "passe a la suivante", "passer a la suivante"],
        plain: ["calendrier", "mail", "finder", "terminal", "calculatrice", "notes", "rappels", "messages", "photos", "plans", "dictionnaire", "app store"])
}
