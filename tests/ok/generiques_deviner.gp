// Des types devinés d'après les données, ou d'après ce qui est attendu.
struct Paire<A, B> { a: A; b: B; }
enum Option<T> { Rien, Un(valeur: T), method(bool) plein() { return match (this) { Un => true; Rien => false; }; } }
class Boite<T> { var x: T; method(T) lit() { return x; } method(Boite<T>) copie() { return Boite { x: x }; } }
class Pile<T> { var t: T[] = []; method(Pile<T>) avec(x: T) { t.push(x); return this; } method(string) toString() { return "Pile${t}"; } }
method(T) id<T>(x: T) { return x; }
method(T[]) deux<T>(a: T, b: T) { return [a, b]; }
method(T) selon<T>(c: bool, a: () => T, b: () => T) { return if (c) a() else b(); }
method affiche<T>(x: T) { println("générique ${x}"); }
method affiche(x: int) { println("entier ${x}"); }
method(int) compte<K, V>(d: V[K]) { return d.length; }
method(T?) dernier<T>(t: T[]) { return if (t.length > 0) t[t.length - 1] else null; }
method(Option<T>) tete<T>(t: T[]) { return if (t.length > 0) Option.Un(t[0]) else Option.Rien; }
method(R) replie<T, R>(t: T[], debut: R, f: (R, T) => R) { var r = debut; for (let x in t) { r = f(r, x); } return r; }
struct Grille<T> { cases: T[3]; method(T) milieu() { return cases[1]; } }
class Noeud<T> { let v: T; weak var parent: Noeud<T>? = null; var fils: Noeud<T>[] = []; }
method main() {
    println(Paire { a: 1, b: "x" });
    println(Paire { a: 1, b: 2.5 } == Paire { a: 1, b: 2.5 });
    let p: Paire<double, double?> = Paire { a: 1, b: null };
    println(p.b == null);
    println(Option.Un(3));
    println(Option.Un(3) == Option.Un(4));
    let o: Option<double> = Option.Un(3);
    println(o);
    println(o == Option.Rien);
    println(o.plein());
    let l: Option<int>[] = [Option.Rien, Option.Un(2)];
    println(l);
    let l2 = [Option.Un(1), Option.Rien];
    println(l2);
    var v = Option.Un("a");
    v = Option.Rien;
    println(v);
    let c = if (l.length > 1) Option.Un('c') else Option.Rien;
    println(c);
    println(Boite { x: 3 }.copie().lit() + 1);
    println(Pile<int> { }.avec(1).avec(2));
    println(id(3) + id(4));
    println(id("a") + "b");
    let d: double = id(3);
    println(d);
    println(deux(1, 2.5));
    let dd: double[] = deux(1, 2);
    println(dd);
    println(selon(true, () => 1, () => 2));
    affiche(3); affiche("a"); affiche<int>(3); affiche(2.5);
    println(compte(["a": 1, "b": 2]));
    println(dernier([[1], [2, 3]])!);
    println(tete(["z"]));
    println(replie([1, 2, 3], "", (r, x) => r + "${x}"));
    println(replie([1, 2, 3], 0.5, (r, x) => r + x));
    let f: (int) => int = id;
    println(f(9));
    println([1, 2].map(x => Boite { x: x }).map(b => b.lit()));
    println(["a", "b"].map(id));
    println(Grille { cases: [1, 2, 3] }.milieu());
    let g: Grille<double> = Grille { cases: [1, 2, 3] };
    println(g);
    let n = Noeud { v: 1 }; let m = Noeud { v: 2, parent: n }; n.fils.push(m);
    println(m.parent!.v);
    let dico: Pile<int>[string] = ["a": Pile { }];
    println(dico["a"]!.avec(4));
    dico["b"] = Pile { };
    println(dico);
    let nul: Option<int>? = null;
    println(nul ?? Option.Rien);
    match (Option.Un(5)) { Un(x) => println(x + 1); Rien => println("rien"); }
    let fonctions = [(x: int) => Option.Un(x), (x: int) => Option.Rien];
    println(fonctions[1](3));
    let paires = [Paire { a: 1, b: "u" }, Paire { a: 2, b: "v" }];
    println(paires.find(q => q.b == "v")!.a);
    let cle: int[Paire<int, char>] = [Paire { a: 1, b: 'x' }: 5];
    println(cle[Paire { a: 1, b: 'x' }] ?? 0);
    let a = 3; let b = 4; let cc = 5;
    println("${a < b} ${b > (cc)}");
    println(deux((a < b), cc > (a)));
}
