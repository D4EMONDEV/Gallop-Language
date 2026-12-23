// Opérations des tableaux : tri, recherche, insertion, suppression, x => ...
enum Dir { Nord, Sud, Est }
enum Boite { Vide, Pleine(contenu: string) }
struct Point { x: int; nom: string; }

class Joueur {
    let nom: string;
    var score: int;
    var amis: Joueur?[] = [];
    method(string) carte() { return "${nom}:${score}"; }
    method(bool) fort(seuil: int) { return score > seuil; }
}

class Equipe {
    var joueurs: Joueur[] = [];
    var seuil: int = 4;
    method(string) forts() { return joueurs.filter(j => j.score > seuil).map(j => j.carte()).join(" "); }
    method(bool) vide() { joueurs = []; return true; }
    method(bool) retire() { joueurs.pop(); return true; }
    method(int) classe(j: Joueur) { return match (j.nom) { "Zoé" => 0; else => j.score; }; }
    method range() { joueurs.sortBy(j => classe(j)); }
}

method(string) ints(t: int[]) { return t.map(x => string(x)).join(" "); }
method(string) trace(s: string) { printf("(${s})"); return s; }
method(int) note(n: int) { printf("[${n}]"); return n; }
method(bool) prudent(js: Joueur[], j: Joueur) { js.pop(); return j.nom.length > 0; }

method main() {
    // Tri par valeur.
    let t = [5, -3, 9, 0, 5, 2];
    t.sort();
    println(ints(t));
    let mots = ["poire", "Zoé", "abricot", "été", "pomme", "", "pom"];
    mots.sort();
    println(mots.join("|"));
    let reels = [2.5, -1.0, 0.0, 1e300];
    reels.sort();
    println(reels.map(r => "${r}").join(" "));
    let zero = 0.0;
    let nans = [3.0, zero / zero, 1.0, 2.0];
    nans.sort();
    println(nans.map(r => "${r}").join(" "));
    let lettres = ['é', 'z', 'a'];
    lettres.sort();
    println(lettres.map(c => string(c)).join(""));
    let vide: int[] = [];
    vide.sort(); vide.reverse(); vide.sortBy(x => x);
    println("${vide.length} ${vide.any(x => true)} ${vide.all(x => false)} [${ints(vide)}] ${vide.find(x => true) == null}");

    // Tri par critère, stable, critère calculé une fois par élément.
    let zoe = Joueur { nom: "Zoé" + "", score: 3 };
    let js = [zoe, Joueur { nom: "Luc" + "", score: 9 }, Joueur { nom: "Ana", score: 5 }, Joueur { nom: "Bob", score: 9 }];
    js.sortBy(j => -j.score);
    println(js.map(j => j.carte()).join(", "));
    js.sortBy(j => j.nom);
    println(js.map(j => j.carte()).join(", "));
    js.sortBy(j => "${j.nom.length}" + "x");
    println(js.map(j => j.nom).join(", "));
    let peu = [3, 1, 2];
    peu.sortBy(n => note(n));
    println(" ${ints(peu)}");
    let comptes = ["le": 3, "chat": 1, "dort": 2];
    let cles = comptes.keys();
    cles.sortBy(m => -comptes.get(m, 0));
    println(cles.join(" "));
    let points = [Point { x: 3, nom: "c" + "3" }, Point { x: 1, nom: "a" + "1" }, Point { x: 2, nom: "b" + "2" }];
    points.sortBy(p => p.x);
    println(points.map(p => p.nom).join(" "));
    points[0].x = 10;
    println("${points[0].x} ${points.find(p => p.x == 10)!.nom} ${points.find(p => p.x == 11) == null}");

    // Grand tableau : ordre et stabilité.
    let grand: Point[] = [];
    var g = 7;
    for (var i = 0; i < 5000; i++) { g = (g * 1103515245 + 12345) % 2147483648; grand.push(Point { x: g / 65536 % 100, nom: "${i}" }); }
    grand.sortBy(p => p.x);
    var erreurs = 0;
    for (var i = 1; i < grand.length; i++) {
        let a = grand[i - 1]; let b = grand[i];
        if (a.x > b.x || (a.x == b.x && a.nom.toInt()! > b.nom.toInt()!)) { erreurs++; }
    }
    println("${erreurs} ${grand.length}");

    // Recherche.
    println("${t.indexOf(5)!} ${t.indexOf(7) == null} ${t.contains(9)} ${t.contains(1)} ${mots.contains("ét" + "é")} ${mots.indexOf("pomme")!}");
    println("${js.contains(zoe)} ${js.contains(Joueur { nom: "Zoé", score: 3 })} ${js.indexOf(zoe)!}");
    println("${[Dir.Sud, Dir.Est].contains(Dir.Est)} ${[Dir.Sud].indexOf(Dir.Nord) == null} ${[1.5, 2].indexOf(2)!}");
    zoe.amis = [null, zoe];
    println("${zoe.amis.indexOf(zoe)!} ${zoe.amis.indexOf(null)!} ${zoe.amis.find(a => a != null && a.score == 3)!.nom}");
    zoe.amis = [];

    // Insertion, suppression, tranche, renversement.
    let l = ["b" + "", "d" + ""];
    l.insert(0, "a" + ""); l.insert(2, "c" + ""); l.insert(l.length, "e" + "");
    println("${l.join("")} ${l.removeAt(1)} ${l.removeAt(l.length - 1)} ${l.join("")}");
    l.removeAt(0);
    let tranche = l.slice(1);
    tranche.push("z");
    println("${l.join("")} ${tranche.join("")} ${l.slice(0, 1).join("")} ${l.slice(2).length} ${l.slice(1, 1).length}");
    let r = [1, 2, 3, 4, 5];
    r.reverse();
    println("${ints(r)} ${ints(r.slice(1, 4))}");
    points.reverse();
    println(points.map(p => p.nom).join(" "));
    let ordre = [trace("x")];
    ordre.insert(note(0), trace("y"));
    println(" ${ordre.join(trace(","))}");

    // Transformer.
    println("${[1, 2, 3].map(x => x * 1.5)[2]} ${["a", "bb"].map(m => m.length)[1]} ${[1, 2].map(x => [x, x + 1])[1][1]}");
    println("${[1, 2, 3, 4].filter(x => x % 2 == 0).map(x => Point { x: x, nom: "p${x}" })[1].nom}");
    println([Boite.Vide, Boite.Pleine("or" + "")].map(b => match (b) { Vide => "rien"; Pleine(c) => c; }).join("/"));
    let notes: int?[] = [1, null, 3];
    println("${notes.filter(n => n != null).length} ${notes.map(n => n == null)[1]} ${notes.find(n => n != null && n > 1)!}");
    println(["b c", "a"].map(p => p.split(' ').map(m => m + "!").join("")).join("."));
    println("${["a", "b"].map(x => ["k": x])[1]["k"]!} ${js.map(j => j)[0] == js[0]}");
    let x = 5;
    println("${[1, 2].map(x => x + 1)[0] + x} ${[[3, 1], [2]].any(t => t.contains(2))} ${[[3, 1], [2]].all(t => t.length > 1)}");

    // Dans une classe ; le corps peut modifier le tableau parcouru.
    let e = Equipe { joueurs: js.copy() };
    println(e.forts());
    e.range();
    println(e.joueurs.map(j => j.nom).join(" "));
    println("${e.joueurs.filter(j => e.vide() && j.fort(1)).length} ${e.joueurs.length}");
    let copie = js.copy();
    println("${copie.filter(j => prudent(copie, j)).length} ${copie.length} ${js.length}");
    e.joueurs = js.copy();
    println("${e.joueurs.map(j => e.vide())[0]} ${e.joueurs.length}");
}
