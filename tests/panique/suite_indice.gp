//! suite_indice.gp:4 : indice 2 hors limites (longueur 2)
method main() {
    let t = [1, 2, 3];
    for (let i in 0..<t.length) { if (t[i] == 2) { t.pop(); } } // la longueur n'est lue qu'une fois
}
