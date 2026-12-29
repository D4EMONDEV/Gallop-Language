// Une date impossible et connue d'avance est refusée par le compilateur.
let ANNEE = 2026;
method f(n: int) {
    println(date()); //! « date » attend une année, un mois et un jour, puis au besoin l'heure. Solution : écris « date(2026, 12, 25) », ou « date(2026, 12, 25, 20, 30, 0) ».
    println(date(2026, 1)); //! « date » attend une année, un mois et un jour, puis au besoin l'heure. Solution : écris « date(2026, 12, 25) », ou « date(2026, 12, 25, 20, 30, 0) ».
    println(date(2026, 1, 2, 3)); //! « date » attend une année, un mois et un jour, puis au besoin l'heure. Solution : écris « date(2026, 12, 25) », ou « date(2026, 12, 25, 20, 30, 0) ».
    println(date(2026, 1, 2, 3, 4, 5, 6)); //! « date » attend une année, un mois et un jour, puis au besoin l'heure. Solution : écris « date(2026, 12, 25) », ou « date(2026, 12, 25, 20, 30, 0) ».
    println(date("a", 1, 2)); //! Pour l'année de « date », j'attendais un « int », et tu donnes un « string ».
    println(date(2026, 1, 2.5)); //! Pour le jour de « date », j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    println(date(ANNEE, 2, 29)); //! Cette date n'existe pas : le jour 29 n'est pas entre 1 et 28.
    println(date(1900, 2, 29)); //! Cette date n'existe pas : le jour 29 n'est pas entre 1 et 28.
    println(date(2024, 2, 30)); //! Cette date n'existe pas : le jour 30 n'est pas entre 1 et 29.
    println(date(n, 2, 30)); //! Cette date n'existe pas : le jour 30 n'est pas entre 1 et 29.
    println(date(n, 4, 31)); //! Cette date n'existe pas : le jour 31 n'est pas entre 1 et 30.
    println(date(n, n, 32)); //! Cette date n'existe pas : le jour 32 n'est pas entre 1 et 31.
    println(date(n, 13, 1)); //! Cette date n'existe pas : le mois 13 n'est pas entre 1 et 12.
    println(date(0, 1, 1)); //! Cette date n'existe pas : l'année 0 n'est pas entre 1 et 9999.
    println(date(n, 1, 1, 24, 0)); //! Cette date n'existe pas : l'heure 24 n'est pas entre 0 et 23.
    println(date(n, 1, 1, 0, 60)); //! Cette date n'existe pas : la minute 60 n'est pas entre 0 et 59.
    println(date(n, n, n, n, n, -1)); //! Cette date n'existe pas : la seconde -1 n'est pas entre 0 et 59.
    println("${date(2024, 2, 29)} ${date(n, 2, 29)} ${date(n, n, 31)} ${date(2000, 2, 29, 23, 59, 59)}");
}
