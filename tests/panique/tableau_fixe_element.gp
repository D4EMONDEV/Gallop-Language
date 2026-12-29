// Deux indices à vérifier : celui du tableau extensible, puis celui du tableau fixe qu'il contient.
method main() {
    let t: int[2][] = [[1, 2]];
    let i = t.length;
    println(t[i][i]); //! tableau_fixe_element.gp:5:13 La place 1 n'existe pas : le tableau n'a qu'un élément, à la place 0.
}
