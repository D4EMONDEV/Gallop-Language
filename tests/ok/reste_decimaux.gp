// Le reste d'une division, entre des nombres à virgule : exact, et du signe du premier, comme entre deux int.
let TOUR = 370.5 % 360;
let INFINI = 1.0 / 0.0;

struct Roue { angle: double; method tourne(de: double) { angle += de; angle %= 360; } }

method(double) reste(a: double, b: double) { return a % b; }

// Le même résultat, en ne retirant b qu'une puissance de deux à la fois : lent, mais chaque pas est exact.
method(double) lent(a: double, b: double) {
    var r = abs(a);
    let pas = abs(b);
    while (r >= pas) {
        var fois = pas;
        while (fois * 2.0 <= r) { fois *= 2.0; }
        r -= fois;
    }
    return if (a < 0.0) -r else r;
}

method main() {
    println(TOUR);
    println("${reste(370.5, 360)} ${reste(-370.5, 360)} ${reste(370.5, -360)} ${7 % 2.5} ${7.5 % 2}");
    println("${reste(6, 3)} ${reste(-6, 3)} ${reste(0.0, 5)} ${reste(1.0, 3)} ${reste(1.0, INFINI)}");
    println("${reste(5, 0)} ${reste(INFINI, 2)} ${reste(0.0 / 0.0, 2)}");
    println("${reste(1e300, 7)} ${reste(1e-300, 3e-310)} ${reste(5e-324, 1)} ${reste(1e308, 5e-324)} ${reste(1.0, 0.1)}");
    var roue = Roue { angle: 350 };
    for (let i in 1..5) { roue.tourne(100.25); }
    println(roue.angle);
    let court: float = 5.5;
    var petit = court % 2;
    petit %= 1;
    println("${court % 2} ${petit}");
    let heures = [25.5, 49.0, 12.0].map(h => h % 24);
    println(heures);
    seedRandom(7);
    var faux = 0;
    for (let i in 1..20000) {
        let a = (random() - 0.5) * pow(2.0, random(-60..60));
        let b = (random() - 0.5) * pow(2.0, random(-60..60));
        if (a % b != lent(a, b)) { faux++; }
    }
    println("${faux} faux");
}
