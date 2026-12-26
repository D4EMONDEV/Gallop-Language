//! dates_heure.gp:4 : date impossible : l'heure 24 n'est pas entre 0 et 23
method main() {
    let h = 24;
    println(date(2026, 1, 31, h, 0));
}
