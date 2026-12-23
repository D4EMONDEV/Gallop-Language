// T? pour tous les types.
struct V { x: int; nom: string; suite: int?; }
struct Boite { v: V?; }

class Fiche {
    let nom: string;
    var age: int?;
    var note: float? = 1.5;
    var tags: string[]?;
    let ville: string?;
    var centre: V?;

    constructor(nom: string, ville: string?) { this.nom = nom; this.ville = ville; }
}

method(int?) moitie(n: int) { if (n % 2 != 0) { return null; } return n / 2; }
method(int) ou(x: int?, defaut: int) { if (x == null) { return defaut; } return x; }
method(string) decrit(x: int?) { if (x != null && x > 10) { return "grand ${x}"; } return "autre"; }
method(string) quoi(x: int) { return "int"; }
method(string) quoi(x: int?) { return "int?"; }
method(V?) cherche(t: V?[], nom: string) {
    for (let v in t) { if (v != null && v.nom == nom) { return v; } }
    return null;
}
method(V) force(v: V?) { if (v != null) { return v; } return V { x: 0, nom: "defaut" + "" }; }
method(V) sortie() { var v: V? = V { x: 9, nom: "loc" + "al" }; if (v == null) { return V { x: 0, nom: "" }; } return v; }

method main() {
    println("${moitie(8)!} ${moitie(7) == null} ${ou(moitie(4), 0)} ${ou(moitie(5), -1)} ${ou(3, 0)}");
    println("${decrit(null)} ${decrit(5)} ${decrit(50)} ${quoi(1)} ${quoi(moitie(2))}");

    var n: int? = 5;
    n += 1;
    n++;
    println("${n} ${n * 2}");
    n = null;
    println("${n == null} ${n != null}");
    let d: double? = 3;
    let f: float? = 0.5;
    let b: bool? = false;
    let c: char? = 'é';
    println("${d!} ${f!} ${b!} ${c!} ${b != null}");

    var s: string? = "a" + "b";
    s += "c";
    println("${s} ${s.length}");
    s = null;
    let t: string[]? = ["x"];
    println("${s == null} ${t.length} ${t[0]}");

    let fiche = Fiche("Zoé", null);
    println("${fiche.age == null} ${fiche.note!} ${fiche.tags == null} ${fiche.ville == null} ${fiche.centre == null}");
    fiche.age = 30;
    fiche.tags = ["m" + "1"];
    fiche.centre = V { x: 1, nom: "cen" + "tre", suite: 4 };
    println("${fiche.age! + 1} ${fiche.tags![0]} ${fiche.centre!.nom} ${fiche.centre!.suite!}");
    fiche.centre = null;
    let ville = Fiche("A", "Pa" + "ris").ville;
    if (ville != null) { println(ville); }

    // Struct facultative : copie, modification en place, références.
    var v: V? = V { x: 1, nom: "un" + "" };
    let copie: V? = v;
    v.x = 2;
    v.nom += "+";
    if (copie != null) { println("${v.x}${v.nom} ${copie.x}${copie.nom} ${copie.suite == null}"); }
    var boite = Boite { v: v };
    println("${boite.v!.nom} ${Boite {}.v == null}");
    boite.v = null;

    let table: V?[] = [null, copie, V { x: 7, nom: "sept" }];
    println("${cherche(table, "sept")!.x} ${cherche(table, "non") == null} ${force(table[0]).nom} ${force(table[1]).nom} ${sortie().nom}");
    table[1] = null;
    let nombres = [1, null, 3];
    var somme = 0;
    for (let x in nombres) { if (x != null) { somme += x; } }
    println("${somme} ${nombres.pop()!} ${nombres.pop() == null} ${nombres.length}");
    nombres.push(null);
    nombres[0] = null;
    println("${nombres[0] == null}");

    var compte: int? = 3;
    while (compte != null) {
        printf("${compte} ");
        if (compte == 1) { compte = null; } else { compte--; }
    }
    println();
}
