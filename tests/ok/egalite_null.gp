// == et != avec une valeur qui peut être null : null n'est égal qu'à null.
enum Sens { Nord, Sud }
enum Forme { Rond(r: double), Vide }
struct Point { x: int; nom: string = "p"; }
struct Paire { a: int?; b: string?; }
class Objet { var nom: string = "a"; var age: int? = null; }
class Boite<T> {
    var v: T?;
    method(bool) contient(x: T) { return v == x; }
    method(bool) comme(x: T?) { return x == v; }
}

method(T?) id<T>(x: T?) { return x; }

method(string?) dit(x: string?) {
    println("  dit ${x ?? "null"}");
    return x;
}

method(int?) compte(x: int?) {
    Total.n++;
    return x;
}
class Total {
    static var n: int = 0;
    static var m: int? = 1;
    static var mot: string? = null;
}

// Changent ce que l'autre côté de « == » vient de lire.
method(int) cinq() { Total.m = 5; return 5; }
method(string) neuf(x: string) { Total.mot = x + "!"; return x + "!"; }
method(int) pousse(t: int[], x: int) { t.push(x); return x; }

method textes() {
    println("${dit("a") == "a"} ${dit(null) == "a"} ${"a" != dit(null)} ${"b" != dit("b")} ${dit("x" + "y") == "x" + "y"}");
    println("${dit("é") == dit("é")} ${dit(null) == dit(null)} ${dit("") == dit(null)} ${dit("") == ""} ${dit(null) != ""}");
    println("${"abc".toBytes().slice(0, 1).toText() == "a"} ${"abc".find(c => c == 'b') == 'b'} ${id<char>(null) == 'b'}");
}

method nombres() {
    println("${compte(3) == 3} ${compte(null) == 3} ${compte(null) != 3} ${3 == compte(3)} ${0 == compte(null)}");
    println("${compte(3) == compte(3)} ${compte(null) == compte(null)} ${compte(3) != compte(null)} ${Total.n} appels");
    println("${compte(3) == 3.0} ${3.5 == compte(3)} ${compte(3) == id<double>(3.0)} ${id<double>(null) == compte(null)}");
    println("${id<double>(0.5) == 0.5} ${id<double>(2.0) == 2} ${id<float>(1.5) == 1.5} ${id<float>(0.5) == id<double>(0.5)}");
    println("${id<float>(0.1) == 0.1} ${0.1 != id<float>(0.1)} ${id<float>(0.1) == id<double>(0.1)}");       // 0.1 devient un float, comme ailleurs
    let nan = 0.0 / 0.0;
    println("${id<double>(nan) == nan} ${id<double>(nan) != id<double>(nan)} ${id<double>(null) != nan}");
    println("${id<bool>(false) == false} ${id<bool>(null) == false} ${id<bool>(null) != true} ${id<bool>(true) == !false}");
}

method composes() {
    let d = id<Sens>(Sens.Sud);
    println("${d == Sens.Sud} ${d == Sens.Nord} ${id<Sens>(null) == Sens.Nord} ${Sens.Nord != id<Sens>(null)}");
    let f = id<Forme>(Forme.Rond(1.5));
    println("${f == Forme.Rond(1.5)} ${f == Forme.Rond(2.5)} ${f == Forme.Vide} ${id<Forme>(null) == Forme.Vide}");
    let p = id<Point>(Point { x: 1 });
    println("${p == Point { x: 1 }} ${p != Point { x: 2 }} ${id<Point>(null) == p} ${p == p}");
    let paire = id<Paire>(Paire { a: null, b: "x" });
    println("${paire == Paire { a: null, b: "x" }} ${paire == Paire { a: 0, b: "x" }} ${paire?.a == null} ${paire?.b == "x"}");
    let t = id<int[]>([1, 2]);
    println("${t == [1, 2]} ${[1] == t} ${[] == t} ${id<int[]>(null) == []} ${id<int[]>(null) != [1]}");
    println("${id<int[2]>([1, 2]) == [1, 2]} ${[0; 2] == id<int[2]>(null)}");
    println("${id<int[string]>(["a": 1, "b": 2]) == ["b": 2, "a": 1]} ${id<int[string]>(null) == ["a": 1]}");
    println("${[[1], [2]].find(x => x == [2]) == [2]} ${["a": 1]["a"] == 1} ${["a": 1]["b"] == 1}");
    let o = Objet { };
    println("${o.age == 3} ${o.age == o.age} ${id<Objet>(o) == o} ${id<Objet>(null) == o}");
}

// Chaque côté est calculé une seule fois, le gauche d'abord, et comparé à ce moment-là.
method ordre() {
    println("${Total.m == cinq()} ${Total.m == cinq()} ${cinq() == Total.m}");
    Total.mot = "a" + "b";
    println("${Total.mot == neuf("c")} ${Total.mot == neuf("c")} ${neuf("d") == Total.mot}");
    let t = id<int[]>([1, 2]);
    println("${t == [1, 2]} ${pousse(t!, 3)} ${t == [1, 2]} ${t != [1, 2]}");
    Total.n = 0;
    if (3 == compte(3) && compte(4) != 3 && compte(null) == compte(null)) { println("${Total.n} appels"); }
    let nombres = [1.5, 2.5];
    if (nombres.find(x => x > 2) == 2.5 && id<Point>(Point { x: compte(1)! }) == Point { x: 1 }) { println("${Total.n} appels"); }
}

method generiques() {
    let b = Boite<int> { v: 3 };
    println("${b.contient(3)} ${b.contient(4)} ${b.comme(null)}");
    let s = Boite<string> { };
    println("${s.contient("")} ${s.comme(null)}");
    let o = Objet { };
    println("${Boite<Objet> { v: o }.contient(o)} ${Boite<Objet> { v: o }.contient(Objet { })}");
    println("${Boite<int[]> { v: [1] }.contient([1])} ${Boite<int[]> { v: [1] }.comme([2])}");
}

// Après « == », la valeur n'est plus null.
method apres(mot: string?, n: int?, o: Objet?) {
    if (mot == "PNG") { println(mot.length); }
    if ("PNG" == mot && mot.length == 3) { println(mot.toLower()); }
    println(if (n == 4) n * 2 else -1);
    if (!(n != 4)) { println(n + 1); }
    if (n != 4 || n + 1 != 5) { println("pas 4"); }
    if (o?.nom == "Zoé") { println(o.nom.length); }
    if (o?.nom != null) { println(o.nom); }
    if (o?.age == 12) { println(o.nom); }
    var suivant = n;
    while (suivant == 4) {
        println(suivant + 10);
        suivant = null;
    }
    if (mot != "PNG") {
        println("autre");
        return;
    }
    println(mot.toLower());
}

method main() {
    textes();
    nombres();
    composes();
    generiques();
    ordre();
    apres("PNG", 4, Objet { nom: "Zoé", age: 12 });
    apres(null, null, null);
    apres("GIF", 5, Objet { });
}
