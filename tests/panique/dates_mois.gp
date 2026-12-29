//! dates_mois.gp:4:13 Cette date n'existe pas : le mois 0 n'est pas entre 1 et 12.
method main() {
    let mois = 0;
    println(date(2026, mois, 1));
}
