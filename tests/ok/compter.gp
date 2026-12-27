// (place ?? départ) += valeur : une place vide part de cette valeur.
enum Dir { Nord, Sud }
struct Point { x: int; y: int; }
struct Case { n: int?; }
class Compte { var total: int?; let amis: int[string] = []; var suite: Compte?; }
class Boite { let cases: Case[] = [Case { n: null }, Case { n: 4 }]; static var vus: int? = null; static var tours: int = 0; }

method(string) suivant() { Boite.tours++; return "k${Boite.tours}"; }
method(int) depart() { printf("[départ]"); return 100; }
method(int) ajout() { printf("[ajout]"); return 1; }
method(int[string]) donne(d: int[string]) { printf("[dictionnaire]"); return d; }
method(int) somme(mots: string[]) {
    let vus: int[string] = [];
    for (let m in mots) { (vus[m] ?? 0) += m.length; }
    return vus.values().sum();
}
method perd(d: int[string]) { (d["x"] ?? return) += 1; println("présente"); }

method main() {
    let coups: int[string] = [];
    for (let m in "le chat et le chien et le loup".split(" ")) { (coups[m] ?? 0) += 1; }
    println(coups);
    (coups["le"] ?? 0)++;
    (coups["max"] ?? 10)--;
    (coups["le"] ?? 0) *= 3;
    (coups["ici"] ?? 5) *= 3;
    (coups["le"] ?? 0) -= 2;
    (coups["le"] ?? 0) /= 3;
    (coups["le"] ?? 0) %= 2;
    println(coups);
    (coups["bits"] ?? 0) |= 6; (coups["bits"] ?? 0) <<= 2; (coups["bits"] ?? 0) ^= 1;
    println(coups["bits"]!);

    let notes: string[string] = [];
    (notes["zoé"] ?? "") += "bien"; (notes["zoé"] ?? "") += '!'; (notes["max"] ?? "début") += " ici";
    println(notes);
    let prix: double[char] = [];
    (prix['a'] ?? 0) += 1.5; (prix['a'] ?? 0) += 2; (prix['b'] ?? 1.5) *= 2;
    println(prix);
    let cases: int[Point] = [];
    for (let i in 1..3) { (cases[Point { x: i % 2, y: 0 }] ?? 0) += i; }
    println(cases);
    let sens: bool[Dir] = [];
    (sens[Dir.Nord] ?? false) |= true;
    println(sens);
    let peutEtre: int?[string] = ["a": null];
    (peutEtre["a"] ?? 7) += 1; (peutEtre["b"] ?? 1) += 1;
    println(peutEtre);

    // Une variable, un champ, un élément.
    var n: int? = null;
    (n ?? 3) += 1;
    println(n + 1);
    let c = Compte { total: null, suite: null };
    (c.total ?? 0) += 5; (c.total ?? 0) += 5; (c.amis["zoé"] ?? 0) += 1;
    println("${c.total!} ${c.amis}");
    let b = Boite { };
    (b.cases[0].n ?? 1) += 1; (b.cases[1].n ?? 1) += 1; (Boite.vus ?? 0) += 1;
    println("${b.cases} ${Boite.vus!}");
    let t: int?[] = [null, 2];
    for (let i in 0..1) { (t[i] ?? 0) += 1; }
    println(t);

    // Chaque partie n'est calculée qu'une fois, de gauche à droite ; le départ, seulement s'il sert.
    let d: int[string] = [];
    (donne(d)[suivant()] ?? depart()) += ajout();
    println(" ${d}");
    (d["k1"] ?? depart()) += ajout();
    println(" ${d}");
    var i = 0;
    let suites = [d, d];
    (suites[i]["k${i + 1}"] ?? 0) += 10;
    println(d);
    for (var j = 0; j < 3; (d["pas"] ?? 0)++) { j++; }
    println(d);
    println(somme(["a", "bcd", "a"]));
    perd(d); d["x"] = 1; perd(d);
    println(d["x"]!);

    // Comme avant, l'autre écriture.
    coups["loup"] = coups.get("loup", 0) + 1; coups["ours"] = coups.get("ours", 0) + 1; coups["ours"] = coups["ours"]! * 5;
    println("${coups["loup"]!} ${coups["ours"]!}");
}
