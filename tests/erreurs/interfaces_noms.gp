interface A { method f(); }
interface B { method h(); }
interface A { } //! Le type « A » existe déjà. Solution : donne un autre nom à celui-ci.
interface D {
    method D(); //! « D » est déjà le nom d'un type.
    method println(); //! « println » est déjà une méthode de Gallop. Solution : choisis un autre nom.
    method k(x: int, x: int); //! Deux paramètres s'appellent « x ».
}
class F { weak var b: B?; weak var c: B; } //! Une référence faible désigne un objet qui peut être null. Solution : donne-lui un type de classe suivi de « ? ».
class Pareil { method f() {} }
class Demande implements A { method f(x: int) {} } //! Il manque à « Demande » ce que demande « A » : « method f() ».
class Champ implements A { let f: int = 1; } //! Il manque à « Champ » ce que demande « A » : « method f() ».
method b(p: Pareil) { let a: A = p; } //! Pour la variable « a », j'attendais un « A », et tu donnes un « Pareil ». Pourquoi : « Pareil » n'implémente pas « A ».
method main() { }
