// Ce qui n'est lu qu'après un test ne doit pas l'être avant, même si la boucle le relit à chaque tour.
class Noeud { let v: int; var suite: Noeud? = null; let t: int[] = []; }
enum Forme { Rond(rayon: int), Carre(cote: int, nom: string), Rien }
interface Animal { method(int) pattes(); }
class Chat implements Animal { let noms: string[] = ["Mimi"]; method(int) pattes() { return 4; } }
class Oiseau implements Animal { let ailes: int = 2; method(int) pattes() { return 2; } }

method(int) avecArret(n: Noeud?, fois: int) {
    var s = 0;
    for (let i in 1..fois) { if (n == null) { break; } s += n.v + n.t.length; }
    return s;
}
method(int) avecTest(n: Noeud?, fois: int) {
    var s = 0;
    for (let i in 1..fois) { if (n != null) { s += n.v * i; } else { s--; } }
    return s;
}
method(int) auMilieu(n: Noeud?, pair: bool, fois: int) {
    var s = 0;
    for (let i in 1..fois) {
        if (pair && n == null) { return s; }
        s += i;
        if (!pair) { continue; }
        s += n!.v;
    }
    return s;
}
method(int) formes(f: Forme, fois: int) {
    var s = 0;
    for (let i in 1..fois) { s += match (f) { Rond(r) => r * i; Carre(c, nom) => c + nom.length; Rien => 1; }; }
    return s;
}
method(int) animaux(a: Animal, fois: int) {
    var s = 0;
    for (let i in 1..fois) { match (a) { Chat(c) => { s += c.noms.length; } Oiseau(o) => { s += o.ailes * 10; } else => {} } s += a.pattes(); }
    return s;
}
method(int) divise(x: int, y: int, fois: int) {
    var s = 0;
    for (let i in 1..fois) { if (y != 0) { s += x / y + x % y; } else { s += i; } }
    return s;
}
method(int) cherche(d: int[string], cles: string[]) {
    var s = 0;
    for (let c in cles) { if (let n = d[c]) { s += n; d[c] = n + 1; } else { s -= 100; d[c] = 1; } }
    return s;
}
method(int) tableau(t: int[]?, k: int, fois: int) {
    var s = 0;
    for (let i in 0..<fois) { if (t == null || k >= t.length) { s--; continue; } s += t[k]; }
    return s;
}

// Quand p est null, la petite boucle recommence ; et quand elle a fini, la grande aussi. Ici, p n'est null que si aucune ne tourne.
class Case { var w: int; }
class Fixe { static var total: int = 0; }
method(int) niveaux(p: Case?) {
    var somme = 73; var i = 3; var j = 3;
    while (j > 0 && Fixe.total >= (i + somme)) {
        var k = 1;
        while (k > 0 && (somme | i) > somme) {
            if (let c = p) {
                somme ^= c.w;
                if ((j & somme) != (i >> 5)) { break; }
            }
        }
    }
    somme = somme * 31 + (i + somme);
    somme = somme * 31 + (i & 65535);
    somme = somme * 31 + somme;
    return somme * 31 + somme;
}
method main() {
    let n = Noeud { v: 5, t: [1, 2] };
    println("${avecArret(null, 3)} ${avecArret(n, 3)} ${avecTest(null, 3)} ${avecTest(n, 3)}");
    println("${auMilieu(null, true, 3)} ${auMilieu(null, false, 3)} ${auMilieu(n, true, 3)}");
    println("${formes(Forme.Rond(3), 4)} ${formes(Forme.Carre(2, "abc"), 4)} ${formes(Forme.Rien, 4)}");
    println("${animaux(Chat { }, 3)} ${animaux(Oiseau { }, 3)}");
    println("${divise(17, 5, 3)} ${divise(17, 0, 3)} ${divise(-17, -1, 3)} ${divise(1 << 63, 3, 2)}");
    let d = ["a": 1, "b": 2];
    println("${cherche(d, ["a", "a", "c", "b", "c", "c", "a"])} ${d}");
    println("${tableau(null, 0, 3)} ${tableau([], 0, 3)} ${tableau([4, 9], 1, 3)} ${tableau([4, 9], 2, 3)}");
    var debut: Noeud? = null;
    for (let i in 1..5) { debut = Noeud { v: i, suite: debut }; }
    var s = 0; var ici = debut;
    while (ici != null) { s = s * 10 + ici.v; if (ici.v == 3) { ici.suite = null; } ici = ici.suite; }
    println(s);
    let c = Case { w: 5 };
    println("${niveaux(null)}"); println("${niveaux(c)}"); c.w = 6; println("${niveaux(c)}");
}
