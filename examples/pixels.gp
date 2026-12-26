// Un dessin de 8 pixels sur 8, rangé dans un seul nombre : un bit par pixel, allumé ou non.

let COTE = 8;
let CHEVAL = 0x143E6EFECE1E3E7F;     // deux chiffres en base 16 par ligne, de haut en bas

// La place d'un pixel : la première ligne occupe les bits les plus à gauche.
method(int) place(x: int, y: int) { return 1 << (COTE - 1 - y) * COTE + (COTE - 1 - x); }

method affiche(titre: string, dessin: int) {
    println("${titre} : 0x${dessin.toHex(16)}, ${dessin.countBits()} pixels allumés");
    for (let y in 0..<COTE) {
        var ligne = "";
        for (let x in 0..<COTE) { ligne += if (dessin & place(x, y) != 0) "██" else "· "; }
        println("  ${ligne}");
    }
    println();
}

// Chaque ligne retournée, de gauche à droite.
method(int) miroir(dessin: int) {
    var resultat = 0;
    for (let y in 0..<COTE) {
        for (let x in 0..<COTE) {
            if (dessin & place(x, y) != 0) { resultat |= place(COTE - 1 - x, y); }
        }
    }
    return resultat;
}

method main() {
    affiche("Le cheval", CHEVAL);
    affiche("Dans l'autre sens", miroir(CHEVAL));
    affiche("En négatif", ~CHEVAL);
    affiche("Une ligne plus bas", CHEVAL >>> COTE);        // >>> : ce qui arrive par le haut est éteint
    affiche("Seulement les bords", CHEVAL ^ (CHEVAL & CHEVAL << 1 & CHEVAL >>> 1 & CHEVAL << COTE & CHEVAL >>> COTE));
}
