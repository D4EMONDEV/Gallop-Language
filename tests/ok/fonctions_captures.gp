class Noeud { var nom: string; var suivant: Noeud? = null; }
struct Point { x: int; nom: string; }
enum Geste { Rien, Fais(action: () => string), Note(texte: string) }

class Bouton {
    let titre: string;
    var clic: ((string) => void)? = null;
    var fois: int = 0;
    let nom: () => string;
    constructor(titre: string) {
        this.titre = titre;
        this.nom = () => "bouton " + titre; // garde le texte, pas l'objet
        clic = s => { fois += 1; println("${this.titre} ${s} ${fois}"); };
    }
}

class Commande {
    let agit: () => string;
    let nom: string = "commande";
    constructor() { agit = decrit; } // une méthode de l'objet encore incomplet, sans danger ici
    method(string) decrit() { return "je suis une " + nom; }
}

class Defaut {
    var f: (int) => int = x => x + 1;
    var g: () => string = () => "g" + "h";
}

method(string) change(f: () => void, s: string) { f(); return s; }

method(string) joue(g: Geste) {
    match (g) {
        Rien => return "rien";
        Fais(action) => { let plus = () => action() + action(); return plus(); }
        Note(texte) => { let f = () => texte; return f(); }
    }
}

method main() {
    // Une variable partagée change au milieu d'une expression.
    var nom = "avant" + "!";
    let echange = () => { nom = "après" + "?"; };
    println(change(echange, nom) + " " + nom);
    nom = "un" + "";
    println("${nom} ${change(echange, nom)} ${nom}");

    var p = Point { x: 1, nom: "p" + "1" };
    let bouge = () => { p.x += 1; p.nom += "'"; };
    bouge(); bouge();
    println("${p.x} ${p.nom}");
    let q = p;
    bouge();
    println("${q.nom} ${p.nom}");

    var t = [1, 2];
    let vide = () => { t = []; };
    for (let x in t) { vide(); println(x); }
    println(t.length);

    var n: Noeud? = Noeud { nom: "a" + "b" };
    let coupe = () => { n = null; };
    println(n!.nom + change(coupe, n!.nom));
    println(n == null);

    let b = Bouton("ok");
    b.clic!("un"); b.clic!("deux");
    let c = b.clic!;
    c("trois");
    b.clic = null; // l'objet gardait une fonction qui le gardait
    println(b.nom());

    println(Defaut {}.f(4));
    println(Defaut {}.g());
    println(joue(Geste.Rien) + joue(Geste.Fais(() => "x" + "y")) + joue(Geste.Note("z")));

    // fonctions imbriquées qui partagent une variable
    var total = 0;
    let deux = () => { let un = () => { total += 1; }; un(); un(); return un; };
    let un = deux();
    un();
    println(total);

    // variable de boucle modifiée par la fonction
    let fs: (() => int)[] = [];
    for (var i = 0; i < 6; i++) {
        let saute = () => { i += 1; return i; };
        if (i == 2) { continue; }
        saute();
        fs.push(saute);
    }
    println(fs.map(f => f()).map(x => string(x)).join(","));
    for (var s = "a"; s.length < 4; s += "b") { let g = () => s; if (s.length == 2) { fs.push(() => g().length); } }
    println(fs[fs.length - 1]());

    // retour null, conversions, facultatifs
    let cherche: (int) => string? = k => { if (k == 1) { return "un"; } return null; };
    let r = cherche(1); if (r != null) { println(r); } println(cherche(2) == null);

    // un nom qui ressemble à ceux du C produit
    var gp_box = 1;
    let gp_lambda = 5;
    let grandit = () => { gp_box += gp_lambda; };
    grandit(); grandit();
    println(gp_box);
}
