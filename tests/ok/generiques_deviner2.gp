// D'autres types à deviner : ce que donnent un dictionnaire, une valeur T?, un « if », un tableau répété, une fonction.
interface Suite<T> {
    method(int) taille();
    method(T) lit(i: int);
    method(T?) dernier() { return if (taille() == 0) null else lit(taille() - 1); }
}
class Liste<T> implements Suite<T> {
    let t: T[];
    constructor(t: T[]) { this.t = t; }
    method(int) taille() { return t.length; }
    method(T) lit(i: int) { return t[i]; }
}
method(K?) cle<K, V>(d: V[K]) {
    for (let k in d) { return k; }
    return null;
}
method(T[]) liste<T>(x: T?) { return if (x == null) [] else [x]; }
method(T?) premier<T>(t: T[]) { return if (t.length > 0) t[0] else null; }
struct Point { x: int; }
struct Boite { p: Point?; d: double? = null; }
class Animal { let nom: string; }
class Chien extends Animal {}
method(T?) lis<T>(texte: string) { return if (texte == "") null else fromJson<T>(texte); }
method(Point?) relis() { return lis("{\"x\":4}"); }
method montre(p: Point?) { println(if (let p = p) "${p.x}" else "rien"); }
method(string) appel<T>(x: T, f: (T) => T) { return "un : ${f(x)}"; }
method(string) appel<T>(x: T, f: (T, T) => T) { return "deux : ${f(x, x)}"; }
method main() {
    let ages = ["Zoé": 12, "Luc": 9];
    println((cle(ages) ?? "personne").length);
    let n: int? = if (ages.length > 1) 3 else null;
    let t = liste(n);
    t.push(4);
    println(t[0] + t[1]);
    println(premier(if (t.length > 5) [] else [1.5, 2]) ?? 0.0);
    println(premier([7; 3])! + 1);
    let double1 = (x: int) => x * 2;
    let somme = (x: int, y: int) => x + y;
    println("${appel(5, double1)}, ${appel(5, somme)}");
    // Une classe reçoit la méthode d'une interface générique, appelée sur la classe ou à travers l'interface.
    let l = Liste(["a", "b"]);
    let s: Suite<string> = l;
    println("${l.dernier() ?? "rien"} ${s.dernier() ?? "rien"} ${Liste<int>([]).dernier() ?? -1}");
    // Le T d'un T? se devine au type attendu, et la valeur peut bien être null.
    let vide: Point? = lis("");
    println(vide == null);
    montre(lis("{\"x\":7}"));
    montre(lis(""));
    montre(relis());
    montre(premier([]));
    let decimal: double? = premier([1, 2]);
    println(decimal ?? 0.5);
    let animal: Animal? = premier([Chien { nom: "Rex" }]);
    println(animal!.nom);
    var p: Point? = lis("{\"x\":9}");
    println(p!.x);
    p = lis("");
    println(p == null);
    println(Boite { p: if (p == null) lis("{\"x\":2}") else lis(""), d: premier([3]) });
    let points: Point?[] = [lis(""), lis("{\"x\":6}"), null];
    println(points);
}
