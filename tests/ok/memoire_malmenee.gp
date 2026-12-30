// Treize façons de faire disparaître une valeur pendant que l'on s'en sert. Chacune doit la garder jusqu'au bout, ou lire null par une référence weak.
// tests/moving.gp relance ce programme avec un moteur qui déplace les tableaux et remplit de déchets la mémoire rendue.
class Noeud {
    var nom: string;
    var suivant: Noeud? = null;
    constructor(nom: string) { this.nom = nom; }
    destructor() { println("  fin de ${nom}"); }
}

// De quoi reprendre aussitôt les places qui viennent d'être rendues.
method bruit() { for (let i in 1..60) { let _ = ["bruit ${i}", "x${i}"]; } }

method tableauVide() {
    let t = [Noeud("un"), Noeud("deux")];
    for (let n in t) { t.clear(); bruit(); println("${n.nom}, dans un tableau vidé"); break; }
}

method chaineCoupee() {
    var debut: Noeud? = Noeud("tête");
    debut!.suivant = Noeud("queue");
    let suite = debut!.suivant!;
    debut = null;
    bruit();
    println("${suite.nom}, sans sa tête");
}

class Boite { var dedans: string[]; constructor(dedans: string[]) { this.dedans = dedans; } }
method(string) champRemplace(b: Boite, t: string[]) { b.dedans = ["autre"]; bruit(); return "${t}"; }

struct Fiche { nom: string; notes: int[]; }
method(string) elementEfface(f: Fiche, tout: Fiche[]) {
    tout.clear();
    for (let i in 1..40) { tout.push(Fiche { nom: "n${i}", notes: [i] }); }
    return "${f}";
}

method dictionnaireVide() {
    let d: string[int] = [];
    for (let i in 1..100) { d[i] = "valeur ${i}"; }
    let gardee = d[50]!;
    d.clear();
    for (let i in 1..300) { d[i * 7] = "autre ${i}"; }
    println(gardee);
    var lettres = 0;
    for (let k, v in d) { if (k % 14 == 0) { let _ = d.remove(k); } lettres += v.length; }
    println("${lettres} lettres, il reste ${d.length} clés");
}

class Pere { let nom: string; let enfants: Enfant[] = []; constructor(nom: string) { this.nom = nom; } }
class Enfant { weak var pere: Pere?; constructor(pere: Pere) { this.pere = pere; } }
method(Enfant) orphelin() {
    let p = Pere("papa ${1}");
    let e = Enfant(p);
    p.enfants.push(e);
    println(e.pere?.nom ?? "personne");
    return e;
}

enum Forme { Rond(couleur: string), Carre(cotes: int[]) }
class Dessin { var forme: Forme; constructor(forme: Forme) { this.forme = forme; } }
method casRemplace() {
    let d = Dessin(Forme.Rond("rouge ${1}"));
    match (d.forme) {
        Rond(couleur) => { d.forme = Forme.Carre([1, 2, 3]); bruit(); println(couleur); }
        Carre(cotes) => { println(cotes); }
    }
    println(d.forme is Carre);
}

class Grille {
    var lignes: int[][] = [[1, 2], [3]];
    method(int) somme(ligne: int[]) {
        lignes.clear();
        lignes.push([9, 9, 9]);
        var s = 0;
        for (let x in ligne) { s += x; }
        return s;
    }
}

class Bouton { var clic: () => void = () => { }; destructor() { println("  bouton parti"); } }
method fonctionQuiSEfface() {
    var b: Bouton? = Bouton { };
    let nom = "clic ${1}";
    b!.clic = () => { b = null; bruit(); println(nom); };
    b!.clic();
    println(b == null);
}

method fonctionsDeTableau() {
    let u = [3, 1, 2];
    println(u.map(x => { u.push(x); if (u.length > 4) { u.clear(); } return x; }).length > 0);
    let w = ["a${1}", "b${2}", "c${3}"];
    println(w.filter(x => { w.clear(); bruit(); return x != "b2"; }));
    var z = [Noeud("z")];
    z = z.filter(n => { z = []; bruit(); return true; });
    println(z[0].nom);
}

method textesPartages() {
    var s = "é${1}";
    let avant = s;
    for (let i in 1..200) { s += "ü${i}"; }
    let morceau = s.substring(3, 9);
    println("${avant} ${s.length}");
    s = "";
    bruit();
    println(morceau);
}

class Compteur { var v: int[]; constructor(v: int[]) { this.v = v; } }
method tachesEnsemble() {
    let c = Compteur([1, 2, 3]);
    let taches: Task<int>[] = [];
    for (let i in 1..50) {
        taches.push(start(() => {
            for (let j in 1..1000) { c.v.push(j); if (c.v.length > 50) { c.v.clear(); } }
            return c.v.length;
        }));
    }
    for (let i in 1..1000) { c.v.push(i); if (c.v.length > 40) { c.v.clear(); } }
    println("${taches.map(t => t.wait()).sum()} et ${c.v.length}");
}

class Maillon { var suivant: Maillon?; let nom: string; constructor(suivant: Maillon?, nom: string) { this.suivant = suivant; this.nom = nom; } }
method longueChaine() {
    var n: Maillon? = null;
    for (let i in 1..300_000) { n = Maillon(n, "m${i}"); }
    println(n!.nom);
    n = null;
    println("trois cent mille objets oubliés d'un coup");
}

method main() {
    tableauVide();
    chaineCoupee();
    let b = Boite(["un ${1 + 1}", "deux ${2 + 2}"]);
    println("${champRemplace(b, b.dedans)} puis ${b.dedans}");
    let fiches = [Fiche { nom: "Zoé ${9}", notes: [1, 2, 3] }];
    println(elementEfface(fiches[0], fiches));
    dictionnaireVide();
    let e = orphelin();
    for (let i in 1..100) { let _ = Pere("p${i}"); }
    println(e.pere?.nom ?? "personne");
    casRemplace();
    let g = Grille { };
    println("${g.somme(g.lignes[0])} et ${g.somme(g.lignes.last())}");
    fonctionQuiSEfface();
    fonctionsDeTableau();
    textesPartages();
    tachesEnsemble();
    longueChaine();
}
