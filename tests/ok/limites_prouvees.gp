// Des boucles dont les calculs ne peuvent pas dépasser, et que le compilateur ne vérifie donc plus : voir compiler/m_ranges.gp. D'autres vont
// jusqu'au dernier nombre possible, sans le dépasser.
let GRAND = 9_223_372_036_854_775_807;
let POIDS = [3, -5, 7, -11];

method(int) reste(a: int, b: int) { return (a % b) * 2_000_000_000_000_000_000; }
method(int) tours(premier: int, dernier: int) {
    var n = 0;
    for (let i in premier..dernier) { n++; }
    return n;
}
method(int) aLenvers(premier: int, dernier: int) {
    var s = 0;
    for (let i in premier..dernier by -1) { s = s ^ i; }
    return s;
}
// Les cases d'une grille rangée ligne après ligne.
method(int) somme(grille: int[], largeur: int, hauteur: int) {
    var s = 0;
    for (let y in 0..<hauteur) { for (let x in 0..<largeur) { s += grille[y * largeur + x] * POIDS[(y + x) % 4]; } }
    return s;
}
method(int?) cherche(grille: int[], de: int, valeur: int) {
    var i = de;
    while (i < 48 && grille[i] != valeur) { i++; }
    if (i == 48) { return null; }
    return if (grille[i / 8 * 8 + i % 8] == valeur) i else cherche(grille, i + 1, valeur);
}
// N'avance que de 4 à la fois : il lui faudrait près de deux ans pour dépasser.
method(int) pas(n: int) {
    var i = 0; var tours = 0;
    while (tours < n) { i += if (tours % 2 == 0) 4 else -3; tours++; }
    return i;
}

method main() {
    println((-4..4).map(k => reste(k, 5)));
    println("${reste(-9, 5)} ${reste(-14, -10)} ${reste(14, -10)}");
    println("${tours(GRAND - 3, GRAND)} ${tours(-GRAND - 1, -GRAND + 2)} ${tours(5, 4)}");
    println("${aLenvers(-GRAND + 2, -GRAND - 1)} ${aLenvers(GRAND, GRAND - 6)}");
    let grille: int[] = [];
    for (let i in 0..<48) { grille.push(i * 37 % 48); }
    println("${somme(grille, 8, 6)} ${somme(grille, 6, 8)} ${somme(grille, 48, 1)}");
    println("${cherche(grille, 0, 47) ?? -1} ${cherche(grille, 30, 5) ?? -1} ${cherche(grille, 47, 90) ?? -1}");
    println("${pas(1001)} ${pas(0)}");
    var puissance = 1; var n = 0;
    while (puissance < GRAND / 2) { puissance *= 2; n++; }
    println("${n} ${puissance}");
    println(1 - GRAND - 2);
}
