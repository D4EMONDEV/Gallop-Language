// Une division par zéro sortie d'une boucle arrête le programme au même moment : après ce qui la précède.
method montre(n: int) { let bouts = ["tour", "${n}", "sur", "${n + 1}"]; println(bouts.join(" ")); }

method(int) partage(x: int, y: int, fois: int) {
    var s = 0;
    for (let i in 1..fois) {
        montre(i);
        s += x / y;             //! boucles_arret_division.gp:8:14 On ne peut pas diviser par zéro.
        // De quoi rendre cette méthode trop longue pour être recopiée là où on l'appelle.
        if (i % 3 == 0) { s ^= i * 7; }
        if (i % 5 == 1) { s = s * 3 + (i << 2); }
        if (s % 11 == 4) { s -= i * i * 5; }
        if (s % 13 == 6) { s = (s >> 1) + x * i; }
        if (s % 17 == 8) { s = s * 5 - x; }
    }
    return s;
}
method main() {
    montre(0);
    println(partage(7, 0, 0));
    println(partage(7, 2, 2));
    println(partage(7, 0, 2));
}
