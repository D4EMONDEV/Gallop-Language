// L'ordre dans lequel les objets disparaissent, et les longues suites d'objets.
class Trace { let nom: string; destructor() { printf("${nom} "); } }
class Noeud { let nom: string; var a: Noeud?; var b: Noeud?; destructor() { printf("${nom} "); } }
class Maille { let v: int; var suite: Maille?; }
class Compte { static var morts: int = 0; }
class Chaine { let v: int; var suite: Chaine?; destructor() { Compte.morts++; } }
class Lien { var suite: Lien?; weak var avant: Lien?; let t: Trace?; }
enum Suite { Fin, Bout(v: int, reste: Suite), Double(a: Suite, b: Suite) }
class Base { let x: Trace; let y: Trace; constructor(x: Trace, y: Trace) { this.x = x; this.y = y; } }
class Fille extends Base { let z: Trace; let w: Trace; constructor(n: string) { super(Trace { nom: n + "x" }, Trace { nom: n + "y" }); z = Trace { nom: n + "z" }; w = Trace { nom: n + "w" }; } }

method(Noeud) arbre(n: string, h: int) {
    return Noeud { nom: n, a: if (h > 0) arbre(n + "a", h - 1) else null, b: if (h > 0) arbre(n + "b", h - 1) else null };
}
method(Suite) suite(n: int) { var s = Suite.Fin; for (let i in 1..n) { s = Suite.Bout(i, s); } return s; }

method main() {
    var r: Noeud? = arbre("n", 2);
    r = null; println("");
    var m: Maille? = null;
    for (let i in 1..500_000) { m = Maille { v: i, suite: m }; }
    m = m!.suite; m = null;
    var c: Chaine? = null;
    for (let i in 1..200_000) { c = Chaine { v: i, suite: c }; }
    let milieu = c!.suite!.suite!;
    c = null; println(Compte.morts);
    println("${milieu.v} ${milieu.suite!.v}");
    var s = suite(300_000); s = Suite.Double(suite(100_000), suite(100_000)); s = Suite.Fin;
    var l: Lien? = null;
    for (let i in 1..5) { let n = Lien { suite: l, avant: null, t: Trace { nom: "t${i}" } }; if (l != null) { l.avant = n; } l = n; }
    println(l!.suite!.avant != null); l = l!.suite; println(l!.avant == null); l = null; println("");
    var f: Fille? = Fille("f"); f = null; println("");
    var liste: Trace[]? = [Trace { nom: "1" }, Trace { nom: "2" }]; liste = null; println("");
    var fais: (() => void)? = null;
    if (true) { let p = Trace { nom: "p" }; let q = Trace { nom: "q" }; fais = () => println("${p.nom}${q.nom}"); }
    fais!(); fais = null; println("fin");
}
