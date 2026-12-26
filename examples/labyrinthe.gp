// Le plus court chemin dans un labyrinthe. Montre « == » entre struct, et une struct comme clé de dictionnaire.

let PLAN = [
    "#########################",
    "#D  #     #       #     #",
    "### # ### # ##### # ### #",
    "#   #   #   #   #     # #",
    "# ##### # ### # ##### # #",
    "#       #   # #       # #",
    "# ######### # ####### # #",
    "#           #         #A#",
    "#########################"
];

struct Case {
    ligne: int;
    colonne: int;

    method(bool) estLibre() { return PLAN[ligne][colonne] != '#'; }

    method(Case[]) voisines() {
        return [
            Case { ligne: ligne - 1, colonne: colonne },
            Case { ligne: ligne + 1, colonne: colonne },
            Case { ligne: ligne, colonne: colonne - 1 },
            Case { ligne: ligne, colonne: colonne + 1 }
        ];
    }
}

method(Case?) trouve(lettre: char) {
    for (let l, texte in PLAN) {
        for (let c, x in texte) {
            if (x == lettre) { return Case { ligne: l, colonne: c }; }
        }
    }
    return null;
}

// Les cases à traverser, arrivée comprise ; aucune si l'on ne peut pas y aller.
method(Case[]) chemin(depart: Case, arrivee: Case) {
    let origine = [depart: depart];     // Case[Case] : d'où l'on vient, pour chaque case déjà vue
    let aVisiter = [depart];
    for (let ici in aVisiter) {         // ce tableau s'allonge en route
        if (ici == arrivee) { break; }
        for (let suite in ici.voisines()) {
            if (suite.estLibre() && !origine.contains(suite)) {
                origine[suite] = ici;
                aVisiter.push(suite);
            }
        }
    }

    let cases: Case[] = [];
    if (!origine.contains(arrivee)) { return cases; }
    var ici = arrivee;
    while (ici != depart) {             // remonte de l'arrivée au départ
        cases.push(ici);
        ici = origine[ici] ?? depart;
    }
    cases.reverse();
    return cases;
}

method main() {
    let depart = trouve('D');
    let arrivee = trouve('A');
    if (depart == null || arrivee == null) {
        println("Il manque D ou A sur le plan");
        return;
    }
    let cases = chemin(depart, arrivee);
    for (let l, texte in PLAN) {
        for (let c, x in texte) {
            let ici = Case { ligne: l, colonne: c };
            printf(if (ici != arrivee && cases.contains(ici)) '.' else x);
        }
        println();
    }
    println(if (cases.length > 0) "Arrivée en ${cases.length} pas" else "Aucun chemin");
}
