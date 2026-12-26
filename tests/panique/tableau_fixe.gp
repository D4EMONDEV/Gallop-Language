method main() {
    var g: int[2][3] = [[1; 3]; 2];
    var j = 0;
    while (true) { g[1][j] = j; j++; } //! indice 3 hors limites (longueur 3)
}
