method main() {
    var g: int[2][3] = [[1; 3]; 2];
    var j = 0;
    while (true) { g[1][j] = j; j++; } //! tableau_fixe.gp:4:20 La place 3 n'existe pas : le tableau a 3 éléments, de 0 à 2.
}
