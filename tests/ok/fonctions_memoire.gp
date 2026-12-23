class Bouton {
    let titre: string;
    var fois: int = 0;
    var clic: (() => void)? = null;
    constructor(titre: string) {
        this.titre = titre;
        weak var moi: Bouton? = this;
        clic = () => {
            let b = moi;
            if (b != null) { b.fois += 1; println("${b.titre} ${b.fois}"); }
            else { println("parti"); }
        };
    }
}
struct Paire { a: () => int; b: string; }
method(() => void) garde(b: Bouton) { return b.clic!; }
method jamais() { let f: () => int = () => { while (true) { println("x"); } }; println("ok"); }
method main() {
    let b = Bouton("ok");
    b.clic!(); b.clic!();
    let c = garde(Bouton("tmp"));
    c();
    jamais();
    var p = Paire { a: () => 1, b: "x" };
    let mod = () => { p = Paire { a: () => 2, b: "y" + "z" }; };
    println(p.a()); mod(); println(p.a() + p.b.length);
    let t = [p.a, () => 5, () => p.b.length];
    p.b = "abcd";
    println(t.map(f => f()).map(x => string(x)).join(" "));
    // une fonction qui se remplace elle-même
    var f: (() => string)? = null;
    f = () => { let vieux = "vieux" + "!"; f = null; return vieux; };
    println(f!());
    println(f == null);
    var n: int? = 3;
    let g = () => { n = null; return 1; };
    if (n != null) { println(n!); }
    println(n! + g());
    println(n == null);
    let k: int? = 4;
    if (k != null) { let h = () => k + 1; println(h()); }
    let d: int[string] = ["a": 1, "b": 2];
    let ff: (() => string)[] = [];
    for (let cle, val in d) { ff.push(() => "${cle}${val}"); if (val == 2) { break; } }
    println(ff.map(z => z()).join(","));
    let recherche = (cible: int) => { for (let cle, val in d) { if (val == cible) { return cle; } } return "?"; };
    println(recherche(2) + recherche(9));
}
