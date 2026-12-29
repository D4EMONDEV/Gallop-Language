// x is Cas(nom) : où ces noms existent.
enum Forme { Rond(r: int), Carre(c: int), Vide }
enum Paire { Deux(a: Forme, b: int) }
let FIXE = 3 is 4; //! Une constante ne peut pas utiliser « is ». Pourquoi : elle est calculée avant de lancer le programme.

method(bool) rond(f: Forme) { return f is Rond(r); } //! Ces noms ne serviraient à rien. Pourquoi : ils n'existent qu'après « && », ou dans la suite d'un « if » ou d'un « while ». Solution : écris « _ » pour ignorer une valeur.

method main() {
    let f = Forme.Rond(3);
    let b = f is Rond(r); //! Ces noms ne serviraient à rien. Pourquoi : ils n'existent qu'après « && », ou dans la suite d'un « if » ou d'un « while ». Solution : écris « _ » pour ignorer une valeur.
    if (!(f is Rond(r))) { println(1); } //! Ces noms ne serviraient à rien. Pourquoi : ils n'existent qu'après « && », ou dans la suite d'un « if » ou d'un « while ». Solution : écris « _ » pour ignorer une valeur.
    if (f is Rond(r) || r > 3) { println(1); } //! Ces noms ne serviraient à rien. Pourquoi : ils n'existent qu'après « && », ou dans la suite d'un « if » ou d'un « while ». Solution : écris « _ » pour ignorer une valeur. | Je ne connais pas le nom « r ».
    if (f is Rond(a, b)) { println(1); } //! « Rond(r: int) » transporte 1 valeur, et tu donnes 2 noms. Solution : écris « _ » pour ignorer une valeur.
    if (f is Rond(r) && f is Carre(r)) { println(r); } //! « r » est déjà déclaré dans ce bloc. Solution : choisis un autre nom.
    if (f is Rond(f)) { println(1); }
    println(r); //! Je ne connais pas le nom « r ».
    if (f is Rond(r)) { println(r); } else { println(r); } //! Je ne connais pas le nom « r ».
    for (var i = 0; f is Rond(r) && r > i; i += r) { } //! Je ne connais pas le nom « r ».
    if (f is Rond(r)) { r = 3; } //! Tu ne peux pas changer « r » : ce nom vient d'un cas.
    let h = f is Rond(r) && f is Carre(c); //! Ces noms ne serviraient à rien. Pourquoi : ils n'existent qu'après « && », ou dans la suite d'un « if » ou d'un « while ». Solution : écris « _ » pour ignorer une valeur.
    let i = f is Rond(r) && r > 3 || r == 1; //! Je ne connais pas le nom « r ».
    while (f is Rond(r)) { println(r); break; }
    println(r); //! Je ne connais pas le nom « r ».
    if (f is Rond(_)) { println(1); }
    if (Paire.Deux(f, 3) is Deux(Rond, n)) { println(n); }
    println([f].filter(x => x is Rond(r)).length); //! Ces noms ne serviraient à rien. Pourquoi : ils n'existent qu'après « && », ou dans la suite d'un « if » ou d'un « while ». Solution : écris « _ » pour ignorer une valeur.
}
