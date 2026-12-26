class Maillon {
    let valeur: int;
    var suivant: Maillon?;
}

public method(Maillon?) liste(valeurs: int[]) {
    var tête: Maillon? = null;
    for (var i = valeurs.length - 1; i >= 0; i--) { tête = Maillon { valeur: valeurs[i], suivant: tête }; }
    return tête;
}

method parcours(début: Maillon?, action: (int) => void) {
    var m = début;
    while (m != null) {
        action(m.valeur);
        m = m.suivant;
    }
}

method(int) longueur(début: Maillon?) {
    var n = 0;
    parcours(début, _x => { n++; });
    return n;
}
