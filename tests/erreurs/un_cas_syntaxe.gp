// « is » n'est suivi que d'un seul cas.
enum Forme { Rond(r: int), Vide }
method f(x: Forme) { println(x is (Rond, Vide)); } //! « is » est suivi d'un seul cas, sans parenthèses ; pour plusieurs :
method g(x: Forme) { println(x is Rond, Vide); }
method h(x: Forme) { println(x is); } //! « ) » attendu après les arguments
method i(x: Forme) { println(x is Rond(3)); } //! nom attendu pour cette donnée du cas
method j(x: Forme) { println(x is Rond.r); }
method k(x: Forme) { println(x is !Vide); } //! pour le contraire de « is », écrivez : !(x is Vide)
method m(x: Forme) { println(x is not Vide); } //! pour le contraire de « is », écrivez : !(x is Vide)
method l(x: Forme) { println(x is Rond is Vide); }
method main() { }
