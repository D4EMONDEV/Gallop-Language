// L'héritage avec les génériques, les surcharges, les fonctions, « weak » et les destructeurs.
// Générique + héritage + surcharges + interfaces + méthode par son nom + weak + destructeurs
interface Visiteur<R> { method(R) nombre(n: int); method(R) somme(a: Noeud, b: Noeud); }
abstract class Noeud { abstract method(string) texte(); weak var parent: Noeud?; method(int) niveau() { return if (parent != null) 1 + parent!.niveau() else 0; } }
class Nombre extends Noeud { let n: int; override method(string) texte() { return "${n}"; } }
class Somme extends Noeud {
    let a: Noeud; let b: Noeud;
    constructor(a: Noeud, b: Noeud) { this.a = a; this.b = b; a.parent = this; b.parent = this; }
    override method(string) texte() { return "(${a.texte()} + ${b.texte()})"; }
}
class Boite<T> { var v: T; constructor(v: T) { this.v = v; } method(T) prend() { return v; } method(string) toString() { return "Boite(${prend()})"; } }
class Double<T> extends Boite<T> { constructor(v: T) { super(v); } override method(T) prend() { println("prend"); return super.prend(); } }
class Triple extends Double<int> { constructor(n: int) { super(n * 3); } override method(int) prend() { return super.prend() + 1; } }
class Paire<A, B> extends Boite<A> { let b: B; constructor(a: A, b: B) { super(a); this.b = b; } }
method(T) ouvre<T>(b: Boite<T>) { return b.prend(); }
class Compteur { protected var n: int = 0; method ajoute(k: int) { n += k; } method ajoute(k: string) { n += k.length; } method(int) lis() { return n; } }
class Bavard extends Compteur { override method ajoute(k: int) { println("+${k}"); super.ajoute(k); } method tout(t: int[]) { for (let x in t) { ajoute(x); } let f: (int) => void = ajoute; f(100); let g = lis; println(g()); } }
class Vide { } class Vide2 extends Vide { } class Vide3 extends Vide2 { let s: string = "x"; }
class Cle { let k: int; }
class Fin { let nom: string; destructor() { println("fin ${nom}"); } }
class Fin2 extends Fin { let autre: Fin; }
class Fin3 extends Fin2 { destructor() { println("fin3 ${nom} ${autre.nom}"); } }
method(string) type(v: Vide) { return match (v) { Vide3(x) => "3${x.s}"; Vide2 => "2"; else => "1"; }; }
method main() {
    let s = Somme(Somme(Nombre { n: 1 }, Nombre { n: 2 }), Nombre { n: 3 });
    println(s.texte());
    match (s.a) { Somme(x) => println("${x.a.niveau()} ${x.niveau()}"); else => {} }
    println(ouvre(Boite(4))); println(ouvre<int>(Triple(4))); println(ouvre<string>(Double("a")));
    println(Triple(1)); let b: Boite<int> = Paire(7, "z"); println(b); let bs: Boite<int>[] = [Triple(1), Paire(1, true)]; println(bs);
    println(b == bs[0]); println(bs.contains(b)); println(bs.map(x => x.prend()).sum());
    let c = Bavard { }; c.tout([1, 2]); c.ajoute("abc"); println(c.lis());
    println(type(Vide { }) + type(Vide2 { }) + type(Vide3 { }));
    let v: Vide? = Vide3 { }; println(match (v) { Vide3 => "trois"; else => "autre"; });
    if (true) { let f: Fin = Fin3 { nom: "a", autre: Fin2 { nom: "b", autre: Fin { nom: "c" } } }; println(f.nom); }
    let q: Vide[string] = ["x": Vide2 { }]; println(q["x"] == null); println(q["y"] == null);
    let t: (Vide) => string = type; println([Vide { }, Vide2 { }, Vide3 { }].map(t).join("-"));
}
