// Une méthode ajoutée qui modifie la struct sur laquelle on l'appelle.
struct Point { x: int; y: int; }
class Boite { let y: int; }
method Point.avance() { x++; }
method Boite.monte() { y++; } //! Tu ne peux plus changer « y » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
method(() => void) Point.plusTard() { avance(); return () => { println(x); }; } //! Cette fonction n'aurait qu'une copie de « this », que « plusTard » modifie. Solution : copie toi-même ce dont elle a besoin, « let copie = this; ».

method main() {
    let p = Point { x: 1, y: 2 };
    p.avance(); //! « avance » modifie la struct, mais « p » est déclaré avec « let ». Solution : déclare-le avec « var ».
    Point { x: 1, y: 2 }.avance(); //! « avance » modifie la struct, mais cette valeur est une copie, qui disparaît aussitôt. Solution : range-la d'abord dans une « var ».
    var v = p;
    v.avance();
    v.plusTard()();
    let f = v.avance; //! « avance » modifie la struct : désignée ainsi, elle n'en modifierait qu'une copie. Solution : écris « () => valeur.avance() ».
    f();
}
