//! dates_avril.gp:4:19 Cette date n'existe pas : le jour 31 n'est pas entre 1 et 30.
method main() {
    for (let mois in 3..12) {
        printf("${date(2026, mois, 31).month} ");
    }
}
