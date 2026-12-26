// Tout un tableau à la fois.
exception Refus { n: int; }

struct Point { x: int; y: int; }

method(int[]) suite(n: int) {
    let t: int[] = [];
    for (let i in 1..n) { t.push(i); }
    return t;
}

method(int) fib(n: int) { return if (n < 2) n else fib(n - 1) + fib(n - 2); }
method(string) crie(s: string) { return s.toUpper(); }

class Image {
    let nom: string;
    method(Image) reduite() { return Image { nom: nom + " réduite" }; }
}

method main() {
    println(suite(10).parallelMap(n => n * n));
    println(["thé", "café"].parallelMap(crie));
    let facteur = 3;
    println(suite(5).parallelMap(n => "${n * facteur}").join("+"));

    // L'ordre reste celui du tableau, quelle que soit la taille.
    for (let n in [0, 1, 2, 7, 8, 9, 31, 100, 1000, 54321]) {
        let t = suite(n);
        if (t.parallelMap(x => x * 2 + 1) != t.map(x => x * 2 + 1)) { println("faux pour ${n}"); }
    }
    println(suite(24).parallelMap(n => fib(n)).sum());

    let fixe: string[3] = ["x", "y", "z"];
    println(fixe.parallelMap(s => s + s));
    println([Point { x: 1, y: 2 }, Point { x: 3, y: 4 }].parallelMap(p => Point { x: p.y, y: p.x }));
    println(["a", "b"].map(n => Image { nom: n }).parallelMap(i => i.reduite()).map(i => i.nom));
    println([[1, 2], [3]].parallelMap(t => { t.push(0); return t; }));

    // Un objet nommé deux fois n'est changé que dans une copie.
    let liste = [1, 2];
    println([liste, liste].parallelMap(t => { t.push(9); return t.length; }));
    let souvent = suite(500).map(i => liste);
    println(souvent.parallelMap(t => { t.push(9); return t.length; }).max() ?? 0);
    println(liste);

    // L'erreur est celle du premier élément refusé, comme avec map.
    for (let essai in 1..5) {
        try {
            suite(300).parallelMap(n => { if (n % 70 == 0) { throw Refus { n: n }; } return n; });
        } catch (e: Refus) { printf("${e.n} "); }
    }
    println("");

    // Après une erreur, on n'en commence plus d'autres.
    let faits = Channel<int>();
    try {
        suite(2000).parallelMap(n => { if (n == 1) { throw Refus { n: n }; } sleep(0.001); faits.send(n); return n; });
    } catch (e: Refus) { }
    faits.close();
    var combien = 0;
    for (let f in faits) { combien++; }
    println(combien < 1500);

    let doux = suite(4).parallelMap(n => { try { if (n == 2) { throw Refus { n: n }; } return n; } catch (e: Refus) { return -e.n; } });
    println(doux);

    // Avec seedRandom, les tirages ne dépendent pas du nombre de processeurs.
    seedRandom(42);
    let a = suite(50).parallelMap(n => random(1..1000));
    seedRandom(42);
    let b = suite(50).parallelMap(n => random(1..1000));
    println(a == b);

    // Dans une tâche, et dans un autre parallelMap.
    println(start(() => suite(4).parallelMap(n => suite(n).parallelMap(k => k * n).sum())).wait());

    // On peut l'arrêter.
    let t = start(() => suite(50).parallelMap(n => { sleep(60); return n; }));
    sleep(0.05);
    t.cancel();
    try { t.wait(); } catch (e: TaskCancelled) { println("arrêté"); }
}
