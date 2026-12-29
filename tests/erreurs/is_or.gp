enum Forme { Rond(r: int), Carre(c: int), Vide }
method f(x: Forme, c: char, n: int, m: int?) {
    if (c is 'a' or 'b' or 'a') {} //! Ce cas est déjà traité plus haut.
    if (n is 1..9 or 5) {} //! Ce cas est déjà traité plus haut.
    if (x is Rond(r) or Vide) {} //! Un cas qui nomme ses données doit être seul après « is ».
    if (x is Rond or Triangle) {} //! L'enum « Forme » n'a pas de cas « Triangle ».
    if (c is 'a' or "b") {} //! Ce cas est de type « string », mais la valeur examinée est de type « char ».
    if (n is 1 or null) {} //! Une valeur de type « int » n'est jamais null.
    if (m is 1 or null) { println(m + 1); } //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    if (!(m is 0 or null)) { println(m + 1); }
    if (m is 1 or 2) { println(m + 1); }
    if (c is 'a' || 'b') {} //! » réunit deux conditions. Solution : pour un autre cas, écris « or », comme « c is 'a' or 'b' ».
}
method main() {}
