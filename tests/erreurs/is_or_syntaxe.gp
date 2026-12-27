enum Forme { Rond(r: int), Carre(c: int), Vide }
method f(n: int) {
    if (n is (1, 2)) {} //! « is » est suivi d'un cas, sans parenthèses ; pour plusieurs : x is Rond or Carre
}
method g(x: Forme) {
    match (x) { Rond or Carre => {} else => {} } //! dans un « match », une virgule sépare les motifs : Nord, Sud => ...
}
method h(c: char) {
    if (c is 'a', 'b') {} //! après « is », c'est « or » qui sépare les motifs : c is 'a' or 'b'
}
method i(c: char) {
    if (c is 'a' or) {} //! « ) » attendu
}
method main() {}
