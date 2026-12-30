// Au bord des int : ce qui tient encore se calcule, et wrap laisse passer ce qui ne tient plus.
let GRAND = 9223372036854775807;
let PETIT = -9223372036854775807 - 1;

struct Compteur { n: int = GRAND; }

// Après le plus grand vient le plus petit, comme sur un compteur de voiture.
method autour(x: int, y: int) {
    println("${wrap(x + y)} ${wrap(x - y)} ${wrap(x * y)} ${wrap(-x)}");
}
// Un calcul dans un autre : tout ce qui est écrit entre les parenthèses.
method(int) empreinte(texte: string) {
    var h = "cbf29ce484222325".toInt(16)!;
    for (let c in texte) { h = wrap((h ^ int(c)) * 0x100000001B3); }
    return h;
}
method(int) melange(t: int[]) {
    var s = 7;
    for (let x in t) { s = wrap(s * 31 + x); }
    return s;
}
method(int) double_(n: int) { return n * 2; }

method main() {
    println(GRAND);
    println(PETIT);
    println(wrap(GRAND + 1) == PETIT);
    println(wrap(6364136223846793005 * 7 + 1));
    println(GRAND - 1 + 1);
    println(PETIT + GRAND);
    println(-GRAND - 1);
    println(3037000499 * 3037000499);
    println(4611686018427387904 * -2);
    println(PETIT / 1);
    println(PETIT % -1);
    println(GRAND / -1);
    autour(GRAND, 1);
    autour(PETIT, 1);
    autour(PETIT, PETIT);
    autour(GRAND, GRAND);
    autour(5000000000, 5000000000);
    println(melange([GRAND, PETIT, 12, -5]));
    println(wrap(pow(3, 50)));
    println(wrap([GRAND, 2].sum()));
    println(wrap(abs(PETIT)));
    println(pow(2, 62));
    println(pow(-2, 63));
    println([GRAND, PETIT, GRAND].sum());
    println(wrap(PETIT / -1));
    var c = Compteur {};
    c.n = wrap(c.n + 1);
    println(c.n);
    c.n -= -1;
    println(c.n);
    // wrap ne change pas ce que font les méthodes appelées.
    println(wrap(double_(4000000000) * 4000000000));
    var x = GRAND - 3;
    for (let _ in 1..3) { x++; }
    println(x);
    for (let i in GRAND - 2..GRAND) { println(i); }
}
