// Une constante n'appelle rien, et un type DateTime du programme n'est pas celui du langage.
let NOEL = date(2026, 12, 25); //! Une constante ne peut pas appeler « date ». Pourquoi : elle est calculée avant de lancer le programme.
class A { static var d: DateTime? = "2026-01-01".toDate(); } //! La valeur de départ d'un « static var » ne peut pas appeler « toDate ». Pourquoi : elle est calculée avant de lancer le programme.
struct DateTime { x: int; }
method f(a: DateTime, t: DateTime[]) {
    println(a < a); //! « < » ne s'applique pas à un « DateTime (dates_noms.gp) » et un « DateTime (dates_noms.gp) ».
    println(a < now()); //! « < » ne s'applique pas à un « DateTime (dates_noms.gp) » et un « DateTime (Gallop) ».
    t.sort(); //! « sort » ne sait pas classer des « DateTime (dates_noms.gp) ». Solution : donne un critère, « sortBy(x => ...) ».
    a.addDays(1); //! « DateTime » n'a pas de méthode « addDays ».
    let d: DateTime = date(2026, 1, 1); //! Pour la variable « d », j'attendais un « DateTime (dates_noms.gp) », et tu donnes un « DateTime (Gallop) ».
}
