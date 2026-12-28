class Noeud {
    constructor(gauche, droite) {
        this.gauche = gauche;
        this.droite = droite;
    }
}

function arbre(hauteur) {
    if (hauteur === 0) return new Noeud(null, null);
    return new Noeud(arbre(hauteur - 1), arbre(hauteur - 1));
}

function compte(n) {
    let total = 1;
    if (n.gauche) total += compte(n.gauche);
    if (n.droite) total += compte(n.droite);
    return total;
}

let total = 0;
for (let i = 0; i < 40; i++) total += compte(arbre(17));
console.log(total);
