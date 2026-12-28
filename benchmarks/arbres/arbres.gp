// Quarante arbres de 262 143 objets chacun : les créer, les parcourir, les oublier.
class Noeud {
    let gauche: Noeud?;
    let droite: Noeud?;
}

method(Noeud) arbre(hauteur: int) {
    if (hauteur == 0) { return Noeud { }; }
    return Noeud { gauche: arbre(hauteur - 1), droite: arbre(hauteur - 1) };
}

method(int) compte(n: Noeud) {
    var total = 1;
    if (let g = n.gauche) { total += compte(g); }
    if (let d = n.droite) { total += compte(d); }
    return total;
}

method main() {
    var total = 0;
    for (let i in 1..40) { total += compte(arbre(17)); }
    println(total);
}
