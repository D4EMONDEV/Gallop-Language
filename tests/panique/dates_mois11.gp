//! dates_mois11.gp:4 : date impossible : le jour 31 n'est pas entre 1 et 30
method main() {
    let mois = 11;
    println(date(2026, mois, 31));
}
