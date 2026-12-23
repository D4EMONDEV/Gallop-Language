// Compte les mots d'un texte tapé au clavier. Ligne vide ou Ctrl-D pour terminer.

method(string) nettoie(mot: string) {
    var propre = "";
    for (let c in mot) {
        if (!".,;:!?".contains(c)) {
            propre += c;
        }
    }
    return propre;
}

method main() {
    let comptes: int[string] = [];

    println("Tape un texte :");
    var ligne = readLine("> ");
    while (ligne != null && ligne != "") {
        for (let brut in ligne.split(' ')) {
            let mot = nettoie(brut);
            if (mot != "") {
                comptes[mot] = comptes.get(mot, 0) + 1;
            }
        }
        ligne = readLine("> ");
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
