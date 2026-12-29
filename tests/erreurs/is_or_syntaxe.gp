enum Forme { Rond(r: int), Carre(c: int), Vide }
method f(n: int) {
    if (n is (1, 2)) {} //! « is » est suivi d'un cas, sans parenthèses. Solution : pour plusieurs cas, écris « x is Rond or Carre ».
}
method g(x: Forme) {
    match (x) { Rond or Carre => {} else => {} } //! Dans un « match », les cas se séparent par une virgule. Solution : écris « Nord, Sud => ... ».
}
method h(c: char) {
    if (c is 'a', 'b') {} //! Après « is », les cas ne se séparent pas par une virgule. Solution : écris « c is 'a' or 'b' ».
}
method i(c: char) {
    if (c is 'a' or) {} //! Il manque « ) » après la condition.
}
method main() {}
