enum Forme { Rond(r: int), Carre(c: int), Vide }
method f(x: Forme, c: char, n: int, m: int?) {
    if (c is 'a' or 'b' or 'a') {} //! déjà
    if (n is 1..9 or 5) {} //! déjà
    if (x is Rond(r) or Vide) {} //! un cas qui nomme ses données doit être seul après « is »
    if (x is Rond or Triangle) {} //! Triangle
    if (c is 'a' or "b") {} //! ce motif est de type « string », mais la valeur examinée est de type « char »
    if (n is 1 or null) {} //! une valeur de type « int » n'est jamais null
    if (m is 1 or null) { println(m + 1); } //! int?
    if (!(m is 0 or null)) { println(m + 1); }
    if (m is 1 or 2) { println(m + 1); }
    if (c is 'a' || 'b') {} //! réunit deux conditions ; pour un autre motif, écrivez « or » : c is 'a' or 'b'
}
method main() {}
