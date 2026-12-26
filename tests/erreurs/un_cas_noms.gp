// x is Cas(nom) : où ces noms existent.
enum Forme { Rond(r: int), Carre(c: int), Vide }
enum Paire { Deux(a: Forme, b: int) }
let FIXE = 3 is 4; //! une constante est calculée avant de lancer le programme : elle ne peut pas utiliser « is »

method(bool) rond(f: Forme) { return f is Rond(r); } //! ces noms ne serviraient à rien : ils n'existent qu'après « && », ou dans la suite d'un « if » ou d'un « while » ; sinon, « _ » ignore une valeur

method main() {
    let f = Forme.Rond(3);
    let b = f is Rond(r); //! ces noms ne serviraient à rien : ils n'existent qu'après « && », ou dans la suite d'un « if » ou d'un « while » ; sinon, « _ » ignore une valeur
    if (!(f is Rond(r))) { println(1); } //! ces noms ne serviraient à rien : ils n'existent qu'après « && », ou dans la suite d'un « if » ou d'un « while » ; sinon, « _ » ignore une valeur
    if (f is Rond(r) || r > 3) { println(1); } //! ces noms ne serviraient à rien : ils n'existent qu'après « && », ou dans la suite d'un « if » ou d'un « while » ; sinon, « _ » ignore une valeur | nom inconnu « r »
    if (f is Rond(a, b)) { println(1); } //! « Rond(r: int) » transporte 1 valeur, 2 noms donnés ; « _ » ignore une valeur
    if (f is Rond(r) && f is Carre(r)) { println(r); } //! « r » est déjà déclarée dans ce bloc
    if (f is Rond(f)) { println(1); }
    println(r); //! nom inconnu « r »
    if (f is Rond(r)) { println(r); } else { println(r); } //! nom inconnu « r »
    for (var i = 0; f is Rond(r) && r > i; i += r) { } //! nom inconnu « r »
    if (f is Rond(r)) { r = 3; } //! « r » vient d'un motif et n'est pas modifiable
    let h = f is Rond(r) && f is Carre(c); //! ces noms ne serviraient à rien : ils n'existent qu'après « && », ou dans la suite d'un « if » ou d'un « while » ; sinon, « _ » ignore une valeur
    let i = f is Rond(r) && r > 3 || r == 1; //! nom inconnu « r »
    while (f is Rond(r)) { println(r); break; }
    println(r); //! nom inconnu « r »
    if (f is Rond(_)) { println(1); }
    if (Paire.Deux(f, 3) is Deux(Rond, n)) { println(n); }
    println([f].filter(x => x is Rond(r)).length); //! ces noms ne serviraient à rien : ils n'existent qu'après « && », ou dans la suite d'un « if » ou d'un « while » ; sinon, « _ » ignore une valeur
}
