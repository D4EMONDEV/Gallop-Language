//! dates_jour.gp:4:13 Cette date n'existe pas : le jour 29 n'est pas entre 1 et 28.
method main() {
    let annee = 2100;
    println(date(annee, 2, 29));
}
