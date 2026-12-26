// method(string) DateTime.nomDuMois() : une méthode ajoutée à un type existant, qu'il vienne du langage, d'un autre fichier ou de celui-ci.
import methodes_ajoutees.outils;

extern "stdlib.h" {
    struct div_t { quot: int; rem: int; }
}

// Les types du langage.
private method(string) DateTime.cachee() { return "d'ici"; }
method(string) DateTime.deux() { return "${cachee()}, ${montree()}, ${addDays(1).nomDuMois()}"; }
method(int) string.voyelles() {
    var n = 0;
    for (let c in this) { if ("aeiouy".contains("${c}")) { n++; } }
    return n;
}
method(string) string.repete(fois: int) { return if (fois <= 0) "" else this + repete(fois - 1); }
method(() => int) string.plusTard() { return () => length + voyelles(); }
method(string) string.initiale() { return if (length == 0) "" else "${this[0].toUpper()}${substring(1)}"; }
method(bool) int.estPair() { return this % 2 == 0; }
method(int) int.entre(min: int, max: int) { return if (this < min) min else if (this > max) max else this; }
method(string) int.surTrois() { return alignRight(3, '0'); }
method(double) double.moitie() { return this / 2.0; }
method(string) char.triple() { return "${this}${this}${this}"; }
method(string) bool.enMots() { return if (this) "oui" else "non"; }

// Les tableaux et les dictionnaires.
method(int) int[].produit() {
    var p = 1;
    for (let x in this) { p *= x; }
    return p;
}
method(double) double[].produit() { return if (length == 0) 1.0 else this[0] * slice(1).produit(); }
method(int) int[].etendue() { return if (length == 0) 0 else max()! - min()! + max(0, 1); }
method int[].ajouteDeux(a: int, b: int) { push(a); this.push(b); this[0] = b; }
method(T?) T[].dernier<T>() { return if (length == 0) null else this[length - 1]; }
method(string) T[].genre<T>() { return "tableau de ${length}"; }
method(string) T[string].genre<T>() { return "dictionnaire de ${length}"; }
method(string) T[].sorte<T>() { return "tableau de tout"; }
method(string) int[].sorte<U>() { let u: U[] = []; return "entiers, sans ${u.length}"; }
method(string) string[].dernier() { return "le texte ${this[length - 1]}"; }
method(U[]) T[].transforme<T, U>(f: (T) => U) {
    let r: U[] = [];
    for (let x in this) { r.push(f(x)); }
    return r;
}
method(string[]) int[string].grands(limite: int) { return keys().filter(k => this[k]! > limite); }
method(K[]) V[K].clesDe<K, V>(valeur: V) {
    let r: K[] = [];
    for (let k, v in this) { if (v == valeur) { r.push(k); } }
    return r;
}
method int[3].vide() { for (let i in 0..<length) { this[i] = 0; } }
method int[3].range() { sort(); reverse(); }

// Les types du programme.
struct Point { x: int; y: int; private marque: int = 4; }
method(int) Point.somme() { return x + y; }
method Point.avance(n: int) { x += n; this.y += n; }
method Point.avanceDeux(n: int) { avance(n); this.avance(n); }
method(Point) Point.miroir() { return this with { x: y, y: x }; }
struct Trait { a: Point; b: Point; }
method Trait.pousse() { a.avance(1); b.avanceDeux(1); }

abstract class Animal {
    let nom: string;
    constructor(nom: string) { this.nom = nom; }
    abstract method(string) cri();
    method(string) presente() { return salue(); }
}
class Chien extends Animal { override method(string) cri() { return "Ouaf"; } }
class Chat extends Animal { override method(string) cri() { return "Miaou"; } }
method(string) Animal.salue() { return "${nom} : ${cri()}"; }
method(string) Animal.appelle(fois: int) { return cri().repete(fois); }
method(string) Chien.salue() { return "le chien ${this.nom} : ${cri()}"; }
method(() => string) Animal.plusTard() { return () => "plus tard, ${salue()}"; }

interface Forme { method(double) aire(); }
class Carre implements Forme { let cote: double; method(double) aire() { return cote * cote; } }
method(double) Forme.volume(hauteur: double) { return aire() * hauteur; }

enum Direction { Nord, Sud }
method(Direction) Direction.oppose() { return match (this) { Nord => Direction.Sud; Sud => Direction.Nord; }; }

exception Panne { code: int; }
method(string) Panne.explique() { return "panne ${code}"; }
method(int) int.ouPanne() { if (this < 0) { throw Panne { code: this }; } return this; }

method(int) Compte.apres(n: int) {
    verse(n);
    ouverts++;
    return lis();
}
method(string) Compte.resume() { return "${nom}, ${BANQUE}, ${ouverts}, ${devise()}, ${secret()}"; }
method(string) secret() { return "secret d'ici"; }   // celui de Compte est « private » : on ne le voit pas

method(T?) Pile<T>.enlevee<T>() { return if (taille() == 0) null else prends(); }
method(int) Pile<int>.total() {
    var t = 0;
    while (let x = enlevee()) { t += x; }
    return t;
}
method(int) div_t.enTout() { return quot + rem; }

method compte<T>(t: T[]) { println("${t.length} : ${t.transforme(x => 2).produit()}"); }

method main() {
    let jour = date(2026, 2, 28);
    println(jour.nomDuMois());
    println(jour.deux());
    println("${"42".estNombre()} ${"4x".estNombre()} ${"bonjour".voyelles()} ${"ab".repete(3)} ${"zoé".initiale().crie()}");
    println("bonjour".plusTard()());
    println("${4.estPair()} ${(-3).entre(0, 9)} ${7.surTrois()} ${(3.0).moitie()} ${'a'.triple()} ${(1 < 2).enMots()}");

    let t = [2, 3, 4];
    println("${t.produit()} ${[1.5, 2.0].produit()} ${t.etendue()}");
    t.ajouteDeux(7, 8);
    println("${t} ${t.dernier()!} ${["a", "b"].dernier()} ${[1.5].dernier<double>()!}");
    println(t.transforme(x => "n${x}").transforme(x => x.length));
    println("${[1, 2].genre<int>()} ${["a": 1.5].genre<double>()} ${["a"].genre()} ${[1].sorte<string>()}");      // plusieurs types, un seul convient
    println(["Zoé": 12, "Max": 3, "Léa": 12].grands(5));
    println(["Zoé": 12, "Max": 3, "Léa": 12].clesDe(12));
    compte(["x"]);
    compte([1, 2]);
    var trois: int[3] = [3, 1, 2];
    trois.range();
    println(trois);
    trois.vide();
    println(trois);

    var p = Point { x: 1, y: 2 };
    p.avance(3);
    p.avanceDeux(10);
    println("${p.somme()} ${p.miroir()}");
    let points = [p, Point { x: 0, y: 0 }];
    points[1].avance(5);
    println(points.map(q => q.somme()));
    var trait = Trait { a: p, b: points[1] };
    trait.pousse();
    println("${trait.a.x} ${trait.b.x} ${p.x}");

    let animaux: Animal[] = [Chien("Rex"), Chat("Tom")];
    for (let a in animaux) { println("${a.salue()}, ${a.presente()}, ${a.appelle(2)}, ${a.plusTard()()}"); }
    println(Chien("Max").salue());
    println((Carre { cote: 3.0 }).volume(2.0));
    println(Direction.Nord.oppose());
    try { println("${3.ouPanne()}"); (-1).ouPanne(); } catch (e: Panne) { println(e.explique()); }

    let c = Compte { nom: "Zoé" };
    println("${c.apres(5)} ${c.resume()}");
    let pile = Pile<int> { };
    pile.pose(4);
    pile.pose(5);
    println("${pile.enlevee()!} ${pile.total()} ${pile.enlevee() ?? -1}");
    println((div_t { quot: 3, rem: 4 }).enTout());

    let f = jour.nomDuMois;         // la méthode elle-même, dans une valeur
    let g: (int, int) => int = (12).entre;
    println("${f()} ${g(0, 9)}");
    let rien: string? = null;
    println("${rien?.estNombre() ?? false} ${rien?.initiale() ?? "rien"}");
    let tache = start(() => "abc".repete(2) + t.dernier()!.surTrois());
    println(tache.wait());
}
