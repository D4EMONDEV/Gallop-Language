// Une méthode générique dans un type ne fait oublier aucune des versions que demandent les autres membres de ce type. Chaque méthode d'ici n'est
// demandée, pour un type donné, qu'à un seul endroit : si le compilateur l'oubliait, rien ne la ferait revenir.
struct A { n: int = 1; }
struct B { n: int = 2; }
struct C { n: int = 3; }
struct D { n: int = 4; }
struct E { n: int = 5; }
struct F { n: int = 6; }
struct G { n: int = 7; }

method(string) dit<T>(x: T) { return "dit ${x}"; }
method(int) compte<T>(t: T[]) { return t.length; }
method(T) meme<T>(x: T) { return x; }
method(T[]) deux<T>(x: T) { return [x, x]; }

class Monde {
    let nom: string = dit(A { });                       // par la valeur d'un champ
    var total: int;
    constructor() { total = compte([B { }, B { }]); }   // par un constructeur
    destructor() { println(dit(B { })); }               // par un destructeur
    method avance() { println("${dit(C { })} ${this.reprend<int>(5)}"); }
    method(T) reprend<T>(x: T) { println(compte(deux(x))); return x; }
    static method(string) partout() { return dit(D { }); }
    method(int) lit() { return fromJson<E>("{\"n\": 50}").n; }
    method(int) tous<T>() { return 1; }
    method fin() { let f = () => dit(F { }); println("${f()} ${tous<G>()}"); }
}

struct Point {
    x: int;
    method(string) texte() { return dit(1.5); }
    method(int) rang<T>(t: T[]) { return x + compte(t); }
    method(int) seul() { return rang(['a', 'b']); }
}

enum Sens {
    Nord, Sud
    method(string) texte() { return dit('n'); }
    method(T) choisi<T>(a: T, b: T) { return if (this is Nord) a else b; }
    method(string) seul() { return choisi("en haut", "en bas"); }
}

interface Parle {
    method(string) mot();
    method(string) phrase() { return dit([1, 2]); }
}
abstract class Bete implements Parle {
    abstract method(string) mot();
    method(string) cri() { return dit(["a"]); }
    method(int) porte<T>(t: T[]) { return compte(t); }
    method(int) seul() { return porte([1.5, 2.5, 3.5]); }
}
class Chien extends Bete {
    override method(string) mot() { return dit(true); }
    method(T?) rien<T>() { return null; }
    method(bool) seulement() { return rien<A>() == null; }
}

class Pile<T> {
    let tout: T[] = [];
    method(string) texte() { return dit(deux(tout.length)); }
    method(U[]) change<U>(f: (T) => U) { return tout.map(f); }
    method(string) seul() { return dit(change(x => "<${x}>")); }
}

exception Rate {
    message: string;
    method(string) texte() { return dit(E { }); }
    method(T) garde<T>(x: T) { return x; }
}

method main() {
    let m = Monde();
    println("${m.nom} ${m.total}");
    m.avance();
    println("${Monde.partout()} ${m.lit()}");
    m.fin();
    let p = Point { x: 10 };
    println("${p.texte()} ${p.seul()}");
    println("${Sens.Nord.texte()} ${Sens.Sud.seul()}");
    let c = Chien { };
    println("${c.mot()} ${c.phrase()} ${c.cri()} ${c.seul()} ${c.seulement()}");
    let pile = Pile<int> { };
    pile.tout.push(3);
    println("${pile.texte()} ${pile.seul()}");
    try { throw Rate { message: "non" }; } catch (e: Rate) { println("${e.texte()} ${e.garde(e.message)}"); }
}
