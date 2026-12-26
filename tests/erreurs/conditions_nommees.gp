// Les noms donnés dans une condition.
class Compte { var limite: int? = null; weak var parent: Compte? = null; }

method(int?) moitie(n: int) { return if (n % 2 == 0) n / 2 else null; }
method rien() { }

method main() {
    let c = Compte { };
    let n = 3;
    if (let x = n) { println(x); } //! cette condition ne teste rien : « int » n'est jamais null
    if (let x = null) { println("rien"); } //! cette condition ne teste rien : cette valeur est toujours null
    if (let x = rien()) { println("rien"); } //! cet appel ne renvoie aucune valeur
    if (let x = absente) { println(x); println(x.nom); } //! nom inconnu « absente »
    if (let x = moitie(n)) { println(x); } else { println(x); } //! nom inconnu « x »
    println(x); //! nom inconnu « x »
    if (let x = moitie(n) && let x = moitie(x)) { println(x); } //! « x » est déjà déclarée dans ce bloc
    if (let x = moitie(n) && x) { println(x); } //! opérande de « && » : « bool » attendu, « int » reçu
    if (x > 2 && let x = moitie(n)) { println(x); } //! nom inconnu « x »
    if (let x = moitie(n)) { x = 4; } //! « x » est déclarée avec « let » et n'est pas modifiable
    while (let x = c.limite) { x++; } //! « x » est déclarée avec « let » et n'est pas modifiable
    while (let x = "abc") { } //! cette condition ne teste rien : « string » n'est jamais null
    let a = if (let x = moitie(n)) x else x; //! nom inconnu « x »
    let b = if (let x = moitie(n)) x else "non"; //! les deux valeurs d'un « if » doivent avoir le même type : « int » et « string »
    if (let p = c.parent) { println(p.limite); p = c; } //! une valeur de type « int? » ne peut pas être affichée ; testez d'abord qu'elle n'est pas null, ou donnez une autre valeur avec « ?? » | « p » est déclarée avec « let » et n'est pas modifiable
}
