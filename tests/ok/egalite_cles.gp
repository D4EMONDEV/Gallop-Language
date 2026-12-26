// Une struct comme clé de dictionnaire.
enum Dir { Nord, Sud }
struct Point { x: int; y: int; }
struct Case { p: Point; nom: string; c: char; dir: Dir; b: bool; }
struct Rien {}
class Carte { let cases: string[Point] = []; static var vues: int[Point] = []; }

method simple() {
    let d: int[Point] = [];
    for (let i in 0..999) { d[Point { x: i % 40 - 20, y: i / 40 }] = i; }
    var somme = 0;
    for (let i in 0..999) { somme += d[Point { x: i % 40 - 20, y: i / 40 }] ?? -100000; }
    println("${d.length} ${somme} ${d.contains(Point { x: 20, y: 0 })} ${d.contains(Point { x: 0, y: -1 })}");
    for (let i in 0..999) { if (i % 3 > 0) { d.remove(Point { x: i % 40 - 20, y: i / 40 }); } }
    for (let i in 0..99) { d[Point { x: 1000, y: i }] = -i; }       // reprend la place des entrées supprimées
    println("${d.length} ${d[Point { x: -20, y: 0 }] ?? -1} ${d[Point { x: -19, y: 0 }] ?? -1} ${d[Point { x: 1000, y: 99 }] ?? -1}");
    println("${d.keys()[1].x} ${d.values()[1]} ${d.get(Point { x: 1000, y: 7 }, 0)} ${d.get(Point { x: 1, y: 1000 }, 5)}");
}

// Les chaînes d'une clé sont retenues par le dictionnaire, et comparées par leur contenu.
method(Case) nouvelle(n: int) {
    return Case { p: Point { x: n, y: -n }, nom: "case ${n}", c: 'é', dir: if (n % 2 == 0) Dir.Nord else Dir.Sud, b: n > 2 };
}
method composee() {
    let d = [nouvelle(1): "un", nouvelle(2): "deux", nouvelle(1): "encore un"];
    println("${d.length} ${d[nouvelle(1)] ?? "?"} ${d[nouvelle(3)] ?? "?"}");
    var autre = nouvelle(2); autre.nom = "x"; println(d.contains(autre));
    autre = nouvelle(2); autre.c = 'e'; println(d.contains(autre));
    autre = nouvelle(2); autre.dir = Dir.Sud; println(d.contains(autre));
    autre = nouvelle(2); autre.b = true; println(d.contains(autre));
    autre = nouvelle(2); autre.p.y = 0; println(d.contains(autre));
    d[nouvelle(3)] ??= "trois";
    d[nouvelle(3)] ??= "jamais";
    let copie = d.copy();
    println("${d.remove(nouvelle(2))} ${d.remove(nouvelle(2))} ${d.length} ${copie.length}");
    for (let k, v in copie) { println("${k.nom} (${k.p.x}, ${k.p.y}) ${v}"); d[k] = v + "!"; }
    for (let k in d) { println(k.nom); }
    println(d.values().join(" "));
    let noms = d.keys().map(k => k.nom);
    println(noms.join(" "));
}

method main() {
    simple();
    composee();
    let c = Carte { };
    c.cases[Point { x: 1, y: 1 }] = "a" + "b";
    println(c.cases[Point { x: 1, y: 1 }] ?? "?");
    Carte.vues[Point { x: 2, y: 2 }] = 3;
    println(Carte.vues[Point { x: 2, y: 2 }] ?? 0);
    let r = [Rien { }: 1];
    r[Rien { }] = 2;
    println("${r.length} ${r[Rien { }] ?? 0}");
}
