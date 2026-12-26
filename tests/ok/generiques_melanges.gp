// Les types génériques avec le reste du langage : constantes, static, surcharges, toString, motifs, comparaisons.
interface Forme { method(double) aire(); }
class Carre implements Forme { let c: double; method(double) aire() { return c * c; } }
class Disque implements Forme { let r: double; method(double) aire() { return r * r * 3; } }
enum Resultat<T, E> {
    Ok(valeur: T), Erreur(raison: E),
    method(Resultat<U, E>) puis<U>(f: (T) => U) {
        return match (this) { Ok(v) => Resultat.Ok(f(v)); Erreur(r) => Resultat.Erreur(r); };
    }
    method(string) toString() { return match (this) { Ok(v) => "ok ${v}"; Erreur(r) => "erreur ${r}"; }; }
}
enum Panne { Lecture, Reseau }
class Registre<T> {
    static let LIMITE = 2;
    private var t: T[] = [];
    method(bool) ajoute(x: T) { if (t.length >= LIMITE) { return false; } t.push(x); return true; }
    method(bool) ajoute(x: T, fois: int) { var ok = true; for (let i in 1..fois) { ok = ajoute(x) && ok; } return ok; }
    static method(Registre<T>) avec(x: T) { let r = Registre<T> { }; r.ajoute(x); return r; }
    method(int) nombre() { return t.length; }
    method(T?) cherche(f: (T) => bool) { return t.find(f); }
}
struct Vec<T> { x: T; y: T; method(T) carre() { return x * x + y * y; } method(Vec<T>) plus(o: Vec<T>) { return Vec { x: x + o.x, y: y + o.y }; } }
interface Boite<T> { method(T) contenu(); method(string) nom() { return "boîte de ${contenu()}"; } }
class Fixe<T> implements Boite<T> { let v: T; method(T) contenu() { return v; } }
class Vieille implements Boite<int> { method(int) contenu() { return 1; } override method(string) nom() { return "vieille"; } }
class Vide<T> { }
method(string) genre<T>(b: Boite<T>) { return match (b) { Vieille => "vieille"; Fixe<int> => "fixe int"; Fixe<T>(f) => "fixe ${f.v}"; else => "autre"; }; }
method(double) somme<T>(t: T[], f: (T) => double) { var s = 0.0; for (let x in t) { s += f(x); } return s; }
method(T) auPlus<T>(x: T, limite: T) { return if (x > limite) limite else x; }
method remplace<T>(t: T[], i: int, x: T) { t[i] = x; }
method(int) rang<T>(t: T[], x: T) { for (let i, y in t) { if (x == y) { return i; } } return -1; }
method(V[K]) inverse<K, V>(d: K[V]) { let r: V[K] = []; for (let c, v in d) { r[v] = c; } return r; }

method main() {
    let r: Resultat<int, Panne> = Resultat.Ok(20);
    println(r.puis(x => x * 2).puis(x => "n${x}"));
    let e: Resultat<int, Panne> = Resultat.Erreur(Panne.Reseau);
    println(e.puis(x => x * 2));
    match (e) { Ok(v) => println(v); Erreur(Panne) => println("panne"); }
    let g = Registre.avec("a");
    println("${g.ajoute("b", 3)} ${g.nombre()} ${Registre.LIMITE} ${g.cherche(x => x == "b") ?? "rien"}");
    println(Vec { x: 1, y: 2 }.plus(Vec { x: 3, y: 4 }).carre());
    println(Vec { x: 0.5, y: 2 }.carre());
    let boites: Boite<int>[] = [Fixe { v: 3 }, Vieille { }];
    println(boites.map(b => b.nom()));
    println(boites.map(b => genre(b)));
    println(genre(Fixe { v: "x" }));
    let formes: Forme[] = [Carre { c: 2 }, Disque { r: 1 }];
    println(somme(formes, f => f.aire()));
    println(somme([1, 2], x => x * 0.5));
    println(auPlus(7, 5));
    println(auPlus(2.5, 5));
    println(auPlus('z', 'm'));
    let t = [1, 2, 3]; remplace(t, 1, 9); println(t);
    println(rang(["a", "b"], "b") + rang([[1], [2]], [2]) + rang([Vec { x: 1, y: 1 }], Vec { x: 0, y: 0 }));
    println(inverse(["a": 1, "b": 2]));
    let v = Vide<int> { }; let w = v; println(v == w);
    let f: (int, int) => int = auPlus; println(f(9, 3));
    let fabrique: (int) => Registre<int> = Registre<int>.avec; println(fabrique(3).nombre());
}
