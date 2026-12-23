struct Vector2 { x: float; y: float; }

struct Corps {
    nom: string;
    pos: Vector2;
    tags: string[];
}

class Noeud {
    let nom: string;
    weak var parent: Noeud?;
    var enfants: Noeud[] = [];

    constructor(nom: string) { this.nom = nom; }

    method ajoute(n: Noeud) {
        n.parent = this;
        enfants.push(n);
    }

    method(int) compte() {
        var total = 1;
        for (let e in enfants) { total += e.compte(); }
        return total;
    }
}

class Sac {
    var objets: string[];

    constructor(n: int) {
        objets = [];
        for (var i = 0; i < n; i++) { objets.push("o" + "${i}"); }
    }

    method(string) vide() {
        objets = ["neuf" + "!"];
        return "ok" + "";
    }

    method(int) retire() {
        objets.pop();
        return 0;
    }
}

method(string) texte(t: int[]) {
    var s = "[";
    for (var i = 0; i < t.length; i++) {
        if (i > 0) { s += ", "; }
        s += "${t[i]}";
    }
    return s + "]";
}

method(string) texte(t: string[]) {
    var s = "";
    for (let x in t) { s += "<" + x + ">"; }
    return s;
}

method(string) texte(t: float[]) { return "float[] ${t[0]}"; }

method(string) cherche(t: string[], debut: string) {
    for (let x in t) {
        let candidat = x + "";
        if (candidat == "saute") { continue; }
        if (candidat == debut) { return x; }
        if (candidat == "stop") { break; }
    }
    return "rien";
}

method(int) trace(n: int) { printf("(${n})"); return n; }
method(int[]) source(t: int[]) { printf("(t)"); return t; }

method remplit(t: int[], n: int) {
    for (var i = 0; i < n; i++) { t.push(i); }
}

method main() {
    // Partage et copie.
    var a = [1, 2, 3];
    var b = a;
    b.push(4);
    var c = a.copy();
    c.push(5);
    println("${texte(a)} ${texte(b)} ${texte(c)} ${a.length}");
    remplit(a, 2);
    println(texte(a));

    // Types des littéraux.
    let mixte = [1, 2.5];
    let f: float[] = [1, 2.5, -3];
    let x: float = 0.1;
    let g = [1, x, 0.2];
    let n = 2;
    let h: float[] = [n, 0.5];
    println("${mixte[0]} ${f[2]} ${g[2]} ${h[0]} ${texte([1.5])} ${texte([1])} ${texte(["s"])}");
    let vide: int[] = [];
    println("${vide.length} ${texte(vide)} ${"abc".length}");
    let grille: int[][] = [[1, 2], [], [3]];
    grille[1].push(9);
    grille[0][1] *= 10;
    println("${texte(grille[0])}${texte(grille[1])}${texte(grille[2])} ${grille[0][0] + grille[2][0]}");

    // Éléments struct : modifiés en place, mais copiés à la lecture.
    let corps = [Corps { nom: "a" + "1", pos: Vector2 { x: 1.0, y: 2.0 }, tags: ["t"] }];
    corps[0].pos.x += 0.5;
    var copie = corps[0];
    copie.pos.x = 100.0;
    copie.nom += "bis";
    copie.tags.push("partage");
    corps[0].nom = "z" + corps[0].nom;
    println("${corps[0].nom} ${corps[0].pos.x} ${copie.nom} ${copie.pos.x} ${corps[0].tags.length}");
    corps[0] = copie;
    corps.push(corps[0]);
    println("${corps[1].nom} ${corps.length}");

    // Objets et null.
    let racine = Noeud("racine");
    racine.ajoute(Noeud("fils"));
    racine.enfants[0].ajoute(Noeud("petit-fils"));
    println("${racine.compte()} ${racine.enfants[0].enfants[0].parent!.nom}");
    let cases: Noeud?[] = [racine, null];
    let premier = cases[0];
    if (premier != null && cases[1] == null) { println(premier.nom); }
    println("${cases[0]!.nom}");
    let auto = [racine, null, racine.parent];
    println("${auto.length}");

    // Ajouter un de ses propres éléments pendant l'agrandissement.
    let mots = ["m" + "0", "m1", "m2", "m3"];
    for (var i = 0; i < 20; i++) { mots.push(mots[i]); }
    println("${mots.length} ${mots[23]} ${mots[4]}");
    mots.push(mots.pop());
    mots[0] = mots[1];
    mots[1] += "+";
    mots[2] += mots[2];
    println("${mots[0]} ${mots[1]} ${mots[2]} ${mots.length}");
    while (mots.length > 0) { mots.pop(); }
    println("${mots.length}");

    // Le tableau change pendant qu'on le lit.
    let sac = Sac(3);
    for (let o in sac.objets) { printf("${o}:${sac.vide()} "); }
    println(texte(sac.objets));
    let s2 = Sac(3);
    println("${s2.objets[2]}${s2.vide()}${s2.objets[0]}");
    let file = [1, 2, 3];
    for (let v in file) {
        if (v < 3) { file.push(v + 10); }
        if (v == 3) { file.pop(); }
        printf("${v} ");
    }
    println("${file.length}");
    println("${cherche(["saute", "b", "stop", "c"], "b")} ${cherche(["saute", "stop", "c"], "c")}");

    // Ordre : tableau, indice, valeur.
    let t = [0, 0, 0];
    source(t)[trace(1)] = trace(7);
    source(t)[trace(2)] += trace(5);
    t[0]++;
    println(" ${texte(t)}");
    println("${source(t)[trace(0)] + trace(9)}");
    let drapeaux = [true, false];
    drapeaux[1] = !drapeaux[1] && drapeaux[0];
    println("${drapeaux[1]}");
    let gros: int[] = [];
    remplit(gros, 300000);
    println("${gros[299999]}");
    for (let ligne in [[1, 2], [3]]) { for (let v in ligne) { printf("${v}"); } }
    println();
}
