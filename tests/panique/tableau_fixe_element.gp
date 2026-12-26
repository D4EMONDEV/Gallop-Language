// Deux indices à vérifier : celui du tableau extensible, puis celui du tableau fixe qu'il contient.
method main() {
    let t: int[2][] = [[1, 2]];
    let i = t.length;
    println(t[i][i]); //! indice 1 hors limites (longueur 1)
}
