// Dans a?.b.c, tout ce qui suit « ?. » n'est calculé que si a n'est pas null.
struct Point {
    x: int; y: int = 0;
    method(Point) plus(d: int) { return Point { x: x + d, y: y }; }
}
class Objet {
    var nom: string = "a";
    var lieu: Point = Point { x: 1 };
    var ami: Objet? = null;
    let liste: int[] = [1, 2, 3];
    var fixe: int[2] = [5, 6];
    let ages: int[string] = ["a": 1];
    var double_: (int) => int = i => i * 2;
    method(Objet) moi() { return this; }
    method(Objet?) suivant() { return ami; }
    method dit(texte: string) { println("${nom} dit ${texte}"); }
    method(string) avec(texte: string) { return nom + texte; }
    destructor() { println("fin de ${nom}"); }
}

// Les mêmes suites, vérifiées une fois pour chaque T.
class Pile<T> {
    let t: T[] = [];
    var sous: Pile<T>? = null;
    method(T?) premier(p: Pile<T>?) { return p?.t[0]; }
    method(string) texte(p: Pile<T>?) { return p?.sous?.t.map(x => "<${x}>").join("") ?? "vide"; }
    method pose(p: Pile<T>?, x: T) { p?.sous?.t[0] = x; }
}

method generique() {
    let nombres = Pile<int> { t: [1, 2], sous: Pile<int> { t: [3] } };
    let mots = Pile<string> { t: ["a", "b"], sous: Pile<string> { t: ["c"] } };
    nombres.pose(nombres, 4);
    mots.pose(mots, "d");
    mots.pose(null, "e");
    println("${nombres.premier(nombres) ?? 0} ${nombres.texte(nombres)} ${nombres.texte(null)}");
    println("${mots.premier(mots) ?? ""} ${mots.texte(mots)} ${mots.premier(null) == null}");
}

method(int) cher(n: int) {
    println("cher ${n}");
    return n;
}

method(Objet?) donne(nom: string?) { return if (nom == null) null else Objet { nom: nom, ami: Objet { nom: nom + "2" } }; }

method suite(o: Objet?) {
    println(o?.nom.length ?? -1);
    println(o?.lieu.x ?? -1);
    println(o?.lieu.plus(cher(4)).plus(5).x ?? -1);
    println(o?.liste[cher(1)] ?? -1);
    println(o?.liste.map(x => x * cher(2)).filter(x => x > 2) ?? []);
    println(o?.fixe[1] ?? -1);
    println(o?.ages["a"] ?? -1);
    println(o?.ages["b"] ?? -1);
    println(o?.double_(cher(3)) ?? -1);
    println(o?.moi().moi().nom.toUpper() ?? "rien");
    println(o?.lieu with { y: cher(9) } ?? Point { x: 0 });
    println(o?.ami?.nom.length ?? -1);
    println(o?.moi().suivant()?.moi().avec("!") ?? "rien");
    println(o?.suivant()?.suivant()?.nom.length ?? -1);
    println(o?.nom.length == null);
    o?.moi().dit("bonjour ${cher(6)}");
    o?.suivant()?.moi().dit("salut");
    o?.liste.push(cher(7));
    println(o?.liste.length ?? -1);
}

method main() {
    generique();
    suite(donne("Zoé"));
    println("---");
    suite(null);
    println("---");
    println(donne("Max")?.moi().moi().avec("...") ?? "rien");       // l'objet disparaît après le dernier appel
    println(donne("Léa")?.suivant()!.nom.length);                   // « ! » termine la suite
    println((donne(null)?.nom ?? "abc").length);
    let texte: string? = "un deux";
    println("${texte?.split(' ')[1].length ?? 0} ${texte?.split(' ')?.length ?? 0}");
    let t: Objet[]? = [Objet { nom: "seul" }, Objet { nom: "dernier" }];
    println(t?.pop()?.nom.length ?? 0);
    println(t?.find(o => o.nom == "seul")?.liste.pop() ?? 0);
    let f: (() => Objet)? = () => Objet { nom: "f" };
    println(if (f != null) f().moi().nom else "");
}
