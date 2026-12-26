// Le jeu de la vie : une cellule naît avec 3 voisines et survit avec 2 ou 3. Montre les tableaux de taille fixe.

struct Monde {
    cases: bool[6][12] = [[false; 12]; 6];  // 6 lignes de 12 cases, rangées dans la struct elle-même

    // Le monde est un tore : ce qui sort d'un côté revient de l'autre.
    method(int) voisines(ligne: int, colonne: int) {
        var total = 0;
        for (let i in -1..1) {
            for (let j in -1..1) {
                let l = (ligne + i + cases.length) % cases.length;
                let c = (colonne + j + cases[0].length) % cases[0].length;
                if ((i != 0 || j != 0) && cases[l][c]) { total++; }
            }
        }
        return total;
    }

    method avance() {
        let avant = this;  // une copie : les cases aussi, sans rien d'autre à écrire
        for (let l in 0..<cases.length) {
            for (let c in 0..<cases[l].length) {
                let n = avant.voisines(l, c);
                cases[l][c] = n == 3 || n == 2 && avant.cases[l][c];
            }
        }
    }

    method(string) dessin() {
        return cases.map(ligne => ligne.map(vivante => if (vivante) "#" else ".").join("")).join("\n");
    }
}

method main() {
    var monde = Monde { };
    // Un planeur : au bout de 4 générations, le même dessin, décalé d'une case en diagonale.
    let planeur: int[5][2] = [[0, 1], [1, 2], [2, 0], [2, 1], [2, 2]];
    for (let position in planeur) { monde.cases[position[0]][position[1]] = true; }

    for (let generation in 0..8) {
        if (generation % 4 == 0) { println("Génération ${generation}\n${monde.dessin()}\n"); }
        monde.avance();
    }
}
