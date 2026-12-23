import outils.texte;

enum Forme { Point, Cercle(rayon: double) }

private class Compte {
    var solde: int[string]? = null;
    weak var parent: Compte?;
    constructor(n: int) { this.solde = ["é": n]; }
}

method(((int, string) => bool)[]) f(x: int) {
    let a = -1 + 2 * 3 % 4 - (5 - 6) == 7 && !b || c < d;
    a.b!.c(1)[2](3);
    x--;
    for (;;) { break; }
    for (let k, v in d) { println("é${k}\n"); }
    if (a) { return; } else if (b) {} else { f(y => y); }
    match (x) {
        Forme.Cercle(r), null => x /= int(2.5);
        else => { let p = match (x) { -3 => 'a'; else => P { x: (1) }; }; }
    }
    let s = if (a) 1 else if (b) 2 else 1 + (if (c) 3 else 4);
    sort((p: P, q) => { return p; });
}
