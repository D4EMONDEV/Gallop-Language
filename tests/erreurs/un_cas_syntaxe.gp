// « is » n'est suivi que d'un seul cas.
enum Forme { Rond(r: int), Vide }
method f(x: Forme) { println(x is (Rond, Vide)); } //! « is » est suivi d'un cas, sans parenthèses. Solution : pour plusieurs cas, écris « x is Rond or Carre ».
method g(x: Forme) { println(x is Rond, Vide); }
method h(x: Forme) { println(x is); } //! Il manque « ) » après les arguments.
method i(x: Forme) { println(x is Rond(3)); } //! Il manque un nom pour cette donnée du cas.
method j(x: Forme) { println(x is Rond.r); }
method k(x: Forme) { println(x is !Vide); } //! « is not » n'existe pas. Solution : pour le contraire de « is », écris « !(x is Vide) ».
method m(x: Forme) { println(x is not Vide); } //! « is not » n'existe pas. Solution : pour le contraire de « is », écris « !(x is Vide) ».
method l(x: Forme) { println(x is Rond is Vide); }
method main() { }
