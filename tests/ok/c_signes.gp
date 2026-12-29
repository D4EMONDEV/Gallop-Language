// Un nombre négatif garde son signe dans une struct du C. Sur ARM64, GCC l'oublie parfois : voir le début du pont, dans compiler/bridge.gp.
extern "c_signes.c" {
    struct Mesure { x: double; n: int; }
    struct Boite { m: Mesure; }
    struct Caisse { b: Boite; }
    struct Court { grand: int; petit: int; }
    method(Mesure) appelle(f: (Boite, int, float, Caisse) => Mesure, n: int);
    method(Mesure) melange(f: (Boite, Court, Caisse) => Mesure, n: int);
    method(Mesure) rend(b: Boite, c: Court, k: Caisse);
}
method main() {
    for (let n in [-2_147_483_648, -58, -1, 0, 1, 2_147_483_646]) {
        println(appelle((b, i, x, k) => { println("${b} ${i} ${x} ${k}"); return Mesure { x: b.m.x, n: b.m.n + 1 }; }, n));
        println(melange((b, c, k) => { println("${b} ${c} ${k}"); return Mesure { x: k.b.m.x, n: k.b.m.n }; }, n));
        let m = Mesure { x: 1.5, n: n };
        println(rend(Boite { m: m }, Court { grand: n, petit: n % 30_000 }, Caisse { b: Boite { m: m } }));
    }
}
