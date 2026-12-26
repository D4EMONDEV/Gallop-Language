// Compte les mots d'un texte tapé au clavier. Ligne vide ou Ctrl-D pour terminer.

// Ce mot sans sa ponctuation. Un texte se parcourt comme un tableau de caractères.
method(string) string.nettoie() { return filter(c => !".,;:!?".contains(c)); }

method main() {
    let comptes: int[string] = [];

    println("Tape un texte :");
    while (let ligne = readLine("> ") && ligne != "") {
        for (let brut in ligne.split(' ')) {
            let mot = brut.nettoie();
            if (mot != "") {
                comptes[mot] = comptes.get(mot, 0) + 1;
            }
        }
    }

    // Les plus fréquents d'abord ; à égalité, dans l'ordre alphabétique.
    let mots = comptes.keys();
    mots.sort();
    mots.sortBy(m => -comptes.get(m, 0));
    for (let mot in mots) {
        println("${mot} : ${comptes.get(mot, 0)}");
    }
    println("${mots.length} ${if (mots.length > 1) "mots différents" else "seul mot"}");

    let longs = mots.filter(m => m.length > 6);
    if (longs.length > 0) {
        println("Mots longs : ${longs.join(", ")}");
    }
}
