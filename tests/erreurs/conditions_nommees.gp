// Les noms donnés dans une condition.
class Compte { var limite: int? = null; weak var parent: Compte? = null; }

method(int?) moitie(n: int) { return if (n % 2 == 0) n / 2 else null; }
method rien() { }

method main() {
    let c = Compte { };
    let n = 3;
    if (let x = n) { println(x); } //! Cette condition ne teste rien : « int » n'est jamais null.
    if (let x = null) { println("rien"); } //! Cette condition ne teste rien : cette valeur est toujours null.
    if (let x = rien()) { println("rien"); } //! Cet appel ne renvoie aucune valeur.
    if (let x = absente) { println(x); println(x.nom); } //! Je ne connais pas le nom « absente ».
    if (let x = moitie(n)) { println(x); } else { println(x); } //! Je ne connais pas le nom « x ».
    println(x); //! Je ne connais pas le nom « x ».
    if (let x = moitie(n) && let x = moitie(x)) { println(x); } //! « x » est déjà déclaré dans ce bloc. Solution : choisis un autre nom.
    if (let x = moitie(n) && x) { println(x); } //! Pour chaque côté de « && », j'attendais un « bool », et tu donnes un « int ». Solution : compare ce nombre, « (...) != 0 ».
    if (x > 2 && let x = moitie(n)) { println(x); } //! Je ne connais pas le nom « x ».
    if (let x = moitie(n)) { x = 4; } //! Tu ne peux plus changer « x » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    while (let x = c.limite) { x++; } //! Tu ne peux plus changer « x » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
    while (let x = "abc") { } //! Cette condition ne teste rien : « string » n'est jamais null.
    let a = if (let x = moitie(n)) x else x; //! Je ne connais pas le nom « x ».
    let b = if (let x = moitie(n)) x else "non"; //! Les deux valeurs d'un « if » doivent avoir le même type, et tu mélanges « int » et « string ».
    if (let p = c.parent) { println(p.limite); p = c; } //! Je ne sais pas afficher un « int? ». Solution : teste d'abord qu'il n'est pas null, ou donne une autre valeur avec « ?? ». | Tu ne peux plus changer « p » : il est déclaré avec « let ». Solution : déclare-le avec « var ».
}
