enum Dir { Nord, Sud, Est }
enum Jeton { Mot(s: string), Table(t: Jeton[string]), Fin }
struct Point { x: int; nom: string; }

class Compte {
    let nom: string;
    var solde: int = 0;
    var notes: double[string] = [];
    var amis: Compte[string]?;
    method(int[string]) resume() { return [nom: solde, "fixe": 1]; }
    method(string) vide(d: string[string]) { d.remove("k"); nom2 = "vidé"; return "v"; }
    var nom2: string = "";
}

method(string) trace(s: string) { printf("(${s})"); return s; }
method(int) total(d: int[string]) { var t = 0; for (let _, v in d) { t += v; } return t; }
method(string) sorte(d: int[string]) { return "dictionnaire"; }
method(string) sorte(d: int[]) { return "tableau"; }

method(string) texte(d: int[string]) {
    var r = "";
    for (let k, v in d) { r += "${k}=${v} "; }
    return r;
}

method(string) premier(d: string[int], min: int) {
    for (let k, v in d) { if (k < min) { continue; } if (k > 100) { break; } return v + "!"; }
    return "aucun";
}

method(int) taille(j: Jeton) {
    return match (j) { Mot(s) => s.length; Table(t) => sommeJetons(t); Fin => 0; };
}
method(int) sommeJetons(t: Jeton[string]) { var n = 0; for (let k, v in t) { n += k.length + taille(v); } return n; }

method main() {
    // Lecture, écriture, ordre d'ajout.
    let ages = ["Zoé": 12, "Luc": 9, "É" + "va": 7];
    ages["Max"] = 30;
    ages["Luc"] = 10;
    println("${ages.length} ${texte(ages)}| ${ages["Zoé"]!} ${ages["Éva"]!} ${ages["zoé"] == null} ${ages.get("x", -1)} ${ages.get("Max", -1)}");
    println("${ages.contains("Luc")} ${ages.contains("")} ${ages.remove("Luc")} ${ages.remove("Luc")} ${texte(ages)}");
    ages["Luc"] = 1;
    println("${texte(ages)}| ${total(ages)} ${sorte(ages)} ${sorte(["a": 1])} ${sorte([1])}");
    let a = ages["Max"];
    if (a != null) { println("${a + 1}"); }

    // Partage et copie.
    let meme = ages;
    let copie = ages.copy();
    meme["n"] = 5;
    copie.remove("Zoé");
    println("${ages.length} ${copie.length} ${ages.contains("Zoé")} ${copie.contains("n")}");

    // Tous les types de clés.
    let parChar: int[char] = [];
    for (let c in "abracadabré") { parChar[c] = parChar.get(c, 0) + 1; }
    for (let c, n in parChar) { printf("${c}${n} "); }
    let parDir = [Dir.Sud: "bas", Dir.Nord: "haut" + ""];
    for (let d, t in parDir) { printf("${d}:${t} "); }
    let parBool = [true: 1.5, false: 2];
    println("${parDir[Dir.Est] == null} ${parDir[Dir.Nord]!} ${parBool[false]!} ${parBool.length}");
    let parInt = [-1: "moins", 0: "zéro", 9223372036854775807: "grand"];
    println("${parInt[-1]!} ${parInt[0]!} ${parInt[9223372036854775807]!} ${parInt[1] == null}");
    println("${premier(parInt, 0)} ${premier(parInt, 1)} ${premier([5: "c" + "inq"], 2)}");

    // Clés construites à l'exécution, plus longues que 8 octets.
    let longues: int[string] = [];
    for (var i = 0; i < 1000; i++) { longues["une clé assez longue ${i}"] = i; }
    println("${longues["une clé assez longue 999"]!} ${longues.length} ${longues["une clé assez longue 1000"] == null}");

    // Valeurs de tous genres.
    let listes: string[][string] = ["a": ["x" + "y"], "b": []];
    listes["b"]!.push("z" + "z");
    println("${listes["a"]![0]} ${listes["b"]![0]} ${listes.keys().length} ${listes.values()[1][0]}");
    let points = ["o": Point { x: 1, nom: "or" + "igine" }];
    var p = points["o"]!;
    p.x = 5;
    println("${points["o"]!.x} ${p.x} ${points["o"]!.nom} ${points["q"] == null}");
    points["o"] = p;
    println("${points["o"]!.x} ${points.get("q", Point { x: 0, nom: "dé" + "faut" }).nom}");
    let peut: int?[string] = ["a": 1, "b": null];
    println("${peut["a"]!} ${peut["b"] == null} ${peut["c"] == null} ${peut.contains("b")} ${peut.contains("c")} ${peut.length}");
    let imbrique: int[string][string] = ["x": ["y": 1]];
    imbrique["x"]!["z"] = 2;
    imbrique["w"] = [];
    println("${imbrique["x"]!.length} ${imbrique["x"]!["z"]!} ${imbrique["w"]!.length}");
    let tables: int[string][] = [[], ["k": 3]];
    tables[0]["n"] = 4;
    println("${tables[0]["n"]! + tables[1]["k"]!}");
    let reels: double[string] = ["a": 1, "b": 2.5];
    println("${reels["a"]!}");

    // Objets, cycles rompus à la main, dictionnaire facultatif.
    let c = Compte { nom: "Zoé" + "" };
    c.notes["maths"] = 15;
    println("${c.notes["maths"]!} ${c.resume()["Zoé"]!} ${c.resume().length} ${c.amis == null}");
    c.amis = ["moi": c];
    let amis = c.amis;
    if (amis != null) { amis["moi"]!.solde += 7; println("${c.solde} ${amis["moi"]!.nom}"); amis.remove("moi"); }
    let jeton = Jeton.Table(["un": Jeton.Mot("abc"), "deux": Jeton.Table(["trois": Jeton.Fin])]);
    println("${taille(jeton)}");

    // Modifier pendant le parcours : les suppressions sont vues, les ajouts aussi.
    let m: int[int] = [];
    for (var i = 0; i < 20; i++) { m[i] = i; }
    var vus = 0;
    for (let k, v in m) {
        vus++;
        m[k] = v * 2;
        if (k % 2 == 0) { m.remove(k + 1); }
        if (k < 100 && k % 5 == 0) { m[k + 100] = 1; }
        for (var i = 0; i < 30; i++) { m[1000 + i] = i; m.remove(1000 + i); }
    }
    println("${vus} ${m.length} ${m[10]!} ${m[11] == null} ${m[110]!}");
    for (let k in m) { m.remove(k); }
    println("${m.length}");
    m[3] = 4;
    println("${m[3]!} ${m.length}");

    // La valeur lue survit à la modification du dictionnaire.
    let t = ["k": "val" + "eur"];
    println("${t["k"]!}${c.vide(t)}${t.length}${c.nom2}");
    println("${t.get("k", "déf" + "aut")}");

    // Ordre d'évaluation.
    let ordre = [trace("k1"): trace("v1"), trace("k2"): trace("v2")];
    ordre[trace("k")] = trace("v");
    println(" ${ordre.length} ${ordre.get(trace("k1"), trace("d"))}");
    let doublon = ["a" + "": 1, "a": 2];
    println("${doublon.length} ${doublon["a"]!}");
    let choix: int[string] = match (doublon.length) { 1 => []; else => ["z": 1]; };
    println("${choix.length}");
}
