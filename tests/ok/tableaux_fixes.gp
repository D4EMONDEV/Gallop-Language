// Tableaux de taille fixe : copiés comme une struct, éléments rangés sur place.

class Joueur { let nom: string; var points: int = 0; }
class Maillon { var suite: Maillon?; var mots: string[2] = ["m" + "1", "m" + "2"]; }
enum Couleur { Rouge, Vert, Bleu }
enum Piece { Vide, Carre(cases: string[4], poids: int[2]) }

struct Point {
    x: int;
    y: int;
    method(string) texte() { return "(${x} ${y})"; }
    method avance(d: int) { x += d; }
}

struct Matrice {
    valeurs: double[2][2] = [[1, 0], [0, 1]];
    nom: string[1] = ["unité" + "!"];

    method(Matrice) fois(m: Matrice) {
        var r = Matrice { nom: [nom[0] + m.nom[0]] };
        for (var i = 0; i < 2; i++) {
            for (var j = 0; j < 2; j++) {
                r.valeurs[i][j] = valeurs[i][0] * m.valeurs[0][j] + valeurs[i][1] * m.valeurs[1][j];
            }
        }
        return r;
    }
    method echange() { valeurs.reverse(); }
    method double2(k: double) { for (var i = 0; i < 2; i++) { ligne(i, k); } }
    method ligne(i: int, k: double) { valeurs[i][0] *= k; this.valeurs[i][1] *= k; }
    method(string) texte() { return valeurs.map(l => l.map(x => string(x)).join(" ")).join(" / ") + " " + nom[0]; }
}

class Plateau {
    var cases: string[3][3] = [["." + ""; 3]; 3];
    var joueurs: Joueur[2];
    let bornes: int[2];
    weak var suivant: Plateau?;

    constructor(a: Joueur, b: Joueur) {
        joueurs = [a, b];
        bornes = [0, 2];
        joueurs[0].points = 1;
        cases[bornes[1]][0] = "x" + "x";
    }

    method(string) texte() { return cases.map(l => l.join("")).join("|"); }
    method(string) vide() { cases = [["-" + "-"; 3]; 3]; return "vidé"; }
    method(int) index() { cases[0][0] = "i" + "i"; return 1; }
}

method(string) texte(t: int[3]) { return t.map(x => string(x)).join(" "); }
method(string) texte(t: int[]) { return "[" + t.map(x => string(x)).join(" ") + "]"; }
method(int[3]) suite(debut: int) { return [debut, debut + 1, debut + 2]; }
method(string[2]) deux(a: string) { let t = [a + "1", a + "2"]; return [t[0], t[1]]; }
method(string[2]) meme(t: string[2]) { return t; }
method(int[2]) bruyant() { println("appelé"); return [1, 2]; }
method(int) coupe(m: Maillon) { m.suite = null; return 1; }
method(int) dit(x: int) { println("dit ${x}"); return x; }

method main() {
    copies();
    grilles();
    remplissages();
    references();
    methodes();
    structs();
    facultatifs();
    fonctions();
}

method copies() {
    var a: int[3] = [3, 1, 2];
    let b = a;
    a[0] = 9;
    a[a.length - 1] += 5;
    println("${texte(a)}, ${texte(b)}, ${texte([1, 2, 3])}, ${texte(suite(7))} ${suite(4)[1]} ${suite(4).length}");
    a = [a[2], a[1], a[0]];
    println(texte(a));
    for (let x in a) { a[2] = 0; a[1]++; printf("${x} "); } // le parcours suit la copie de départ
    println(texte(a));
    a = [7, 1, 9];
    let copie = a.copy();
    copie.push(0);
    println(texte(copie) + texte(a.slice(1)) + texte(a.slice(0, 2)) + texte(a.filter(x => x > 2)));
    let f: float[2] = [1, 2.5];
    let d: double[2] = [1; 2];
    println("${f[0] + f[1]} ${d[1]}");
    let c: Couleur[2] = [Couleur.Vert, Couleur.Bleu];
    for (let x in c) { printf("${x} "); }
    println(c.contains(Couleur.Rouge));
}

method grilles() {
    var g: int[2][3] = [[0; 3]; 2];
    for (var i = 0; i < g.length; i++) { for (var j = 0; j < g[i].length; j++) { g[i][j] = i * 10 + j; } }
    let ligne = g[1];
    g[1][2] = 99;
    g[0] = ligne;
    println("${texte(g[0])} / ${texte(g[1])} / ${texte(ligne)}");
    g.reverse();
    g[0].reverse();
    println(g.map(l => texte(l)).join(" / "));
    // Des tableaux fixes dans un extensible, et l'inverse.
    let paires: int[2][] = [[1, 2], [3, 4]];
    paires.push([5, 6]);
    paires[0][1] = 20;
    paires[2].reverse();
    let copie = paires[1];
    paires[1][0] = 30;
    paires.sortBy(p => -p[0]);
    println(paires.map(p => "${p[0]}:${p[1]}").join(" ") + " ${copie[0]}");
    var listes: int[][2] = [[1], []];
    let memes = listes;
    listes[1].push(2);
    listes[0] = [7, 8];
    println(texte(memes[0]) + texte(memes[1]) + texte(listes[0]));
}

method remplissages() {
    let n = 3;
    let t = [n * 2; n];
    t.push(1);
    println(texte(t) + " ${[true; 0].length} ${["a"; n - 1].join("-")}");
    let lignes = [[0; 2]; 3];
    lignes[0].push(1);
    println("${lignes[0].length} ${lignes[1].length}");
    let joueurs = [Joueur { nom: "j" + "!" }; 2];
    joueurs[0].points = 5;
    println("${joueurs[1].points} ${joueurs[1].nom}");
    println(texte([dit(4); dit(2)]));
    println(bruyant().length);
    let vides: int?[2] = [null; 2];
    println("${vides[0] == null}");
    let listes: string[][2] = [[]; 2];
    listes[1].push("z");
    println("${listes[0].length}${listes[1].length}");
    let calculs: ((int) => int)[2] = [x => x + n; 2];
    println(calculs[1](4));
}

method references() {
    var t = deux("a" + "b");
    let avant = t;
    t[0] = "neuf" + "!";
    t[1] += "?";
    println(t.join(",") + " " + avant.join(",") + " " + meme(deux("c"))[1]);
    let p = Plateau(Joueur { nom: "Zoé" + "" }, Joueur { nom: "Léo" + "" });
    println("${p.texte()} ${p.joueurs[0].nom} ${p.joueurs[0].points}");
    let gardee = p.cases[2];
    println(gardee[0] + p.vide() + gardee.join("") + p.texte());
    println("${p.cases[0][0]} ${p.cases[p.index()][0]} ${p.cases[0][0]}"); // lus dans l'ordre
    p.cases[p.index()][2] = p.vide();
    println(p.texte());
    for (let ligne in p.cases) {
        p.cases = [["+"; 3]; 3];
        printf(ligne.join("") + " ");
    }
    for (let j in p.joueurs) { if (j.nom == "Zoé") { continue; } println(j.nom); }
    for (let mot in deux("m")) { if (mot.length == 2) { println(mot); break; } }
    // L'indice fait disparaître l'objet où le tableau est rangé.
    let m = Maillon { suite: Maillon { } };
    println(m.suite!.mots[coupe(m)]);
    m.suite = Maillon { };
    m.suite!.mots[coupe(m)] += "!";
    println(m.suite == null);
    let piece = Piece.Carre(["a" + "a", "b", "c", "d"], [1, 2]);
    println(match (piece) { Vide => "vide"; Carre(cases, poids) => cases.join("") + "${poids[1]}"; });
}

method methodes() {
    var t: string[4] = ["pomme" + "s", "fig" + "ue", "kiwi" + "", "abricot" + ""];
    println("${t.indexOf("kiwi")!} ${t.contains("noix")} ${t.any(m => m.length > 6)} ${t.all(m => m != "")}");
    println(t.find(m => m.contains('g'))! + " " + t.filter(m => m.length > 4).join(" "));
    t.sortBy(m => m.length);
    println(t.join(" "));
    t.sort();
    println(t.join(" "));
    let longueurs: int[4] = t.map(m => m.length);
    println(longueurs.map(x => string(x)).join(" "));
    let initiales = t.map(m => m[0]).copy();
    initiales.pop();
    println("${initiales.length}");
    // Le critère modifie le tableau qui contient celui que l'on trie.
    let groupes: string[2][] = [["bb" + "", "a" + ""], ["d" + "", "c" + ""]];
    groupes[0].sortBy(m => { if (groupes.length < 9) { groupes.push(["z" + "", "y" + ""]); } return m.length; });
    println("${groupes.length} ${groupes[0].join(" ")} ${groupes[1].join(" ")}");
}

method structs() {
    var p: Point[2] = [Point { x: 1, y: 2 }; 2];
    p[1].avance(4);
    for (var i = 0; i < 2; i++) { p[i].avance(1); p[i].y *= i; }
    p[0] = Point { x: p[1].x, y: 0 };
    println(p.map(q => q.texte()).join(""));
    var m = Matrice { valeurs: [[1, 2], [3, 4]], nom: ["m" + ""] };
    let depart = m;
    m.echange();
    m.double2(2);
    println("${m.texte()}, ${m.fois(Matrice { }).texte()}, ${depart.fois(depart).texte()}");
    let toutes = [m; 2];
    toutes[1].valeurs[0][0] = 0.5;
    toutes[1].nom[0] += "2";
    toutes[1].double2(10);
    println("${toutes[0].texte()}, ${toutes[1].texte()}");
}

method facultatifs() {
    var t: int[2]? = null;
    println(t == null);
    t = [1, 2];
    t[1] = 5;
    println("${t[0] + t[1]} ${t.length}");
    let trous: string?[3] = ["a" + "b", null, "c"];
    println(trous.filter(m => m != null).length);
    let notes: int[2][string] = ["Zoé": [12, 15]];
    notes["Léo"] = [8, 9];
    let zoe = notes["Zoé"];
    if (zoe != null) { println(zoe[1]); }
    println("${notes["Léo"]![0]} ${notes["Max"] == null} ${notes.get("Max", [0; 2])[1]}");
    for (let nom, deux in notes) { printf("${nom} ${deux[0]} "); }
    println("");
}

method fonctions() {
    var t: int[3] = [1, 2, 3];
    let ajoute = (x: int) => { t[0] += x; t.reverse(); };
    ajoute(10);
    println(texte(t));
    let fixe = t;
    let lit = (i: int) => fixe[i] * 2;
    println("${lit(2)} ${[0, 1].map(lit)[1]}");
    let applique: ((int[3]) => int[3], int[3]) => string = (f, u) => texte(f(u));
    println(applique(u => [u[2], u[1], u[0]], t));
    println(texte(t.map(x => { t[2] = 0; return x; })) + " " + texte(t));
}
