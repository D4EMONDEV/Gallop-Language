// Classes, struct, enums et méthodes génériques.
class Pile<T> {
    private var elements: T[] = [];
    method empile(x: T) { elements.push(x); }
    method(T?) depile() { return if (elements.length > 0) elements.pop() else null; }
    method(int) taille() { return elements.length; }
    static method(Pile<T>) vide() { return Pile { }; }
}

struct Paire<A, B> {
    a: A;
    b: B;
    method(Paire<B, A>) retourne() { return Paire { a: b, b: a }; }
}

enum Resultat<T> {
    Ok(valeur: T), Erreur(message: string),
    method(T) ou(defaut: T) { return match (this) { Ok(v) => v; Erreur => defaut; }; }
}

method(T?) premier<T>(t: T[]) { return if (t.length > 0) t[0] else null; }
method(U[]) change<T, U>(t: T[], f: (T) => U) {
    let r: U[] = [];
    for (let x in t) { r.push(f(x)); }
    return r;
}

method(Resultat<int>) lit(s: string) {
    let n = s.toInt();
    if (n == null) { return Resultat.Erreur("pas un nombre : ${s}"); }
    return Resultat.Ok(n);
}

method(int) compte<T>(t: T[], i: int) { return if (i >= t.length) 0 else 1 + compte(t, i + 1); }
// Deux méthodes génériques qui s'appellent l'une l'autre.
method(int) pair<T>(t: T[]) { return if (t.length == 0) 0 else 1 + impair(t.slice(1)); }
method(int) impair<T>(t: T[]) { return if (t.length == 0) 0 else 1 + pair<T>(t.slice(1)); }
method main() {
    let p = Pile<int> { };
    p.empile(1); p.empile(2);
    println("${p.taille()} ${p.depile()!}");
    let q: Pile<string> = Pile { };
    q.empile("a");
    println(q.depile() ?? "rien");
    println(Pile<double>.vide().taille());
    let r: Pile<double> = Pile.vide();
    r.empile(1);
    println(r.depile() ?? 0.0);
    let c = Paire { a: 1, b: "x" };
    println(c);
    println(c.retourne());
    let d: Paire<double, string> = Paire { a: 1, b: "x" };
    println(d);
    println(lit("12"));
    println(lit("zut").ou(-1));
    println(premier([4, 5]) ?? 0);
    println(premier<string>([]) ?? "vide");
    println(change([1, 2, 3], x => "n${x}"));
    println(change(["a", "bb"], s => s.length).sum());
    println("${compte([1, 2, 3], 0)} ${compte(["a"], 0)} ${pair([1.5, 2.5])}");
}
