// La dernière valeur est le plus grand des entiers : i s'y arrête sans aller plus loin, mais ce qui suit dépasse.
method(int) fin(premier: int, dernier: int) {
    var tours = 0;
    for (let i in premier..dernier) { tours += 1; println(i); }
    return tours;
}
method(int) apres(premier: int, dernier: int) {
    var s = 0;
    for (let i in premier..dernier) { s = i + 1; } //! limites_dernier_tour.gp:9:43 9223372036854775807 + 1 est trop grand pour un « int ».
    return s;
}
method main() {
    let grand = 9_223_372_036_854_775_807;
    println(fin(grand - 2, grand));
    println(apres(grand - 5, grand - 1) == grand);
    println(apres(grand - 5, grand));
}
