// Interfaces génériques, classes génériques qui les implémentent, héritage de corps.
interface Comparable<T> {
    method(int) compare(autre: T);
    method(bool) avant(autre: T) { return compare(autre) < 0; }
}
class Joueur implements Comparable<Joueur> {
    let nom: string;
    let score: int;
    method(int) compare(autre: Joueur) { return score - autre.score; }
    method(string) toString() { return "${nom} (${score})"; }
}
method(T) meilleur<T>(t: T[]) {
    var m = t[0];
    for (let x in t) { if (m.avant(x)) { m = x; } }
    return m;
}
interface Suite<T> {
    method(T?) suivant();
    method(T[]) tout() {
        let r: T[] = [];
        var x = suivant();
        while (x != null) { r.push(x); x = suivant(); }
        return r;
    }
}
class Compte implements Suite<int> {
    var n: int = 0;
    method(int?) suivant() { if (n >= 3) { return null; } n++; return n; }
}
class Fois<T, U> implements Suite<U> {
    let source: Suite<T>;
    let f: (T) => U;
    constructor(source: Suite<T>, f: (T) => U) { this.source = source; this.f = f; }
    override method(U[]) tout() { let r: U[] = []; for (let x in source.tout()) { r.push(f(x)); } return r; }
    method(U?) suivant() { let x = source.suivant(); return if (x != null) f(x) else null; }
}
// Une liste chaînée
class Noeud<T> { let valeur: T; var suivant: Noeud<T>? = null; destructor() { println("fin ${valeur}"); } }
class Liste<T> {
    private var tete: Noeud<T>? = null;
    private var taille: int = 0;
    static let NOM = "liste";
    constructor() { }
    constructor(valeurs: T[]) { for (let v in valeurs) { ajoute(v); } }
    method ajoute(v: T) { let n = Noeud { valeur: v }; n.suivant = tete; tete = n; taille++; }
    method pour(f: (T) => void) { var n = tete; while (n != null) { f(n.valeur); n = n.suivant; } }
    method(Liste<U>) change<U>(f: (T) => U) {
        let r = Liste<U>();
        pour(x => r.ajoute(f(x)));
        r.taille = taille;
        return r;
    }
    method(string) toString() { let t: string[] = []; pour(x => t.push("${x}")); return "<${t.join(" ")}>"; }
}
struct Boite<T> { contenu: T; vus: int[3] = [0; 3]; method remplace(x: T) { contenu = x; vus[0]++; } }
enum Arbre<T> { Vide, Noeud(gauche: Arbre<T>, valeur: T, droite: Arbre<T>),
    method(Arbre<T>) avec(x: T) {
        return match (this) {
            Vide => Arbre.Noeud(Arbre.Vide, x, Arbre.Vide);
            Noeud(g, v, d) => if (x < v) Arbre.Noeud(g.avec(x), v, d) else Arbre.Noeud(g, v, d.avec(x));
        };
    }
    method(T[]) liste() {
        return match (this) { Vide => []; Noeud(g, v, d) => joint(joint(g.liste(), [v]), d.liste()); };
    }
}
method(T[]) joint<T>(a: T[], b: T[]) { let r = a.copy(); for (let x in b) { r.push(x); } return r; }
method(T) max3<T>(a: T, b: T, c: T) { let m = if (a > b) a else b; return if (m > c) m else c; }
class Cache<K, V> {
    private var valeurs: V[K] = [];
    let calcul: (K) => V;
    var appels: int = 0;
    method(V) get(cle: K) {
        let v = valeurs[cle];
        if (v != null) { return v; }
        appels++;
        let nouveau = calcul(cle);
        valeurs[cle] = nouveau;
        return nouveau;
    }
}
method main() {
    let js = [Joueur { nom: "Zoé", score: 3 }, Joueur { nom: "Max", score: 9 }];
    println(meilleur(js));
    println(Compte { }.tout());
    let f = Fois<int, string>(Compte { }, x => "n${x}");
    println(f.tout());
    let g: Suite<double> = Fois(Compte { }, (x: int) => x * 1.5);
    println(g.suivant() ?? 0.0);
    match (g) { Fois<int, double>(h) => println("Fois"); else => println("autre"); }
    let l = Liste([1, 2, 3]);
    println(l);
    println(l.change(x => x * 2.5));
    println(l.change(x => "${x}!"));
    println(Liste<int>.NOM); println(Liste.NOM);
    var b = Boite { contenu: "a" };
    b.remplace("b");
    println(b);
    println(b == Boite { contenu: "b", vus: [1, 0, 0] });
    var a: Arbre<int> = Arbre.Vide;
    for (let x in [5, 2, 8, 1]) { a = a.avec(x); }
    println(a.liste());
    println(a);
    println("${max3(1, 5, 2)} ${max3('a', 'c', 'b')} ${max3(1, 2.5, 2)}");
    let c = Cache { calcul: (n: int) => n * n };
    println("${c.get(4)} ${c.get(4)} ${c.appels}");
    let d: Cache<string, int> = Cache { calcul: s => s.length };
    println(d.get("abc"));
    let e: int?[] = [null, 3];
    let bb = Boite<int?> { contenu: null };
    println(bb.contenu == null);
    let p: (int[], int[]) => int[] = joint;
    println(p([1], [2]));
}
