// Une constante n'appelle rien, et un type DateTime du programme n'est pas celui du langage.
let NOEL = date(2026, 12, 25); //! elle ne peut pas appeler « date »
class A { static var d: DateTime? = "2026-01-01".toDate(); } //! elle ne peut pas appeler « toDate »
struct DateTime { x: int; }
method f(a: DateTime, t: DateTime[]) {
    println(a < a); //! « < » ne s'applique pas à « DateTime (dates_noms.gp) » et « DateTime (dates_noms.gp) »
    println(a < now()); //! « < » ne s'applique pas à « DateTime (dates_noms.gp) » et « DateTime (Gallop) »
    t.sort(); //! « sort » ne sait pas classer des « DateTime (dates_noms.gp) »
    a.addDays(1); //! « DateTime » n'a pas de méthode « addDays »
    let d: DateTime = date(2026, 1, 1); //! « DateTime (dates_noms.gp) » attendu, « DateTime (Gallop) » reçu
}
