//! dates_mois9.gp:4:13 Cette date n'existe pas : le jour 31 n'est pas entre 1 et 30.
method main() {
    let mois = 9;
    println(date(2026, mois, 31));
}
