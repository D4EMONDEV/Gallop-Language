interface A { method f(); }
interface B { method h(); }
interface A { } //! le type « A » est déjà défini
interface D {
    method D(); //! « D » est déjà le nom d'un type
    method println(); //! « println » est une méthode intégrée
    method k(x: int, x: int); //! deux paramètres portent le nom « x »
}
class F { weak var b: B?; weak var c: B; } //! une référence faible doit avoir un type de classe « T? »
class Pareil { method f() {} }
class Demande implements A { method f(x: int) {} } //! il manque à « Demande » ce que demande « A » : method f()
class Champ implements A { let f: int = 1; } //! il manque à « Champ » ce que demande « A » : method f()
method b(p: Pareil) { let a: A = p; } //! « A » attendu, « Pareil » reçu ; « Pareil » n'implémente pas « A »
method main() { }
