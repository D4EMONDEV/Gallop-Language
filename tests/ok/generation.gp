// Cas précis de la génération de C : durée de vie des valeurs, blocs qui se terminent, noms et textes.
struct Rien { }

enum Forme { Rond(r: double), Boite(contenu: string[]), Aucune }

class Noeud {
    var nom: string = "noeud";
    var liste: string[] = ["a", "b"];
    var table: string[string] = ["x": "y"];
    var formes: Forme[] = [];
    var voisin: Noeud?;
    weak var parent: Noeud?;

    // Remplace la liste et le dictionnaire pendant qu'on les lit.
    method(int) vide() { liste = ["c" + nom, "d" + nom]; table = ["x": "z" + nom]; return 1; }
    method(string) cle() { vide(); return "x"; }
    method(double) oublie() { formes = []; return 2; }
}

class Compteur {
    var n: int;
    var ajoute: (int) => void;
    var essai: (int) => int;

    constructor(debut: int) {
        n = debut;
        var total = debut;
        ajoute = (x: int) => { if (x < 0) { return; } total += x; println("total ${total}"); };
        essai = (x: int) => { if (x < 0) { return -1; } return x * 2; };
        if (debut > 5) { return; }
        n += 1;
    }
}

method(string) decrit(f: Forme) {
    match (f) {
        Rond(r) => return "rond ${r}";
        Boite(contenu) => return contenu.join("+");
        Aucune => return "aucune";
    }
}

method(string) nomme(texte: string) { // toujours terminée par le match, dont la valeur doit être libérée
    match (texte + "!") {
        "a!" => return "A" + texte;
        else => return texte + texte;
    }
}

method(Noeud?) monte(n: Noeud) { weak var p = n.parent; return p; }
method(int) compte() { var n = 1; let plus = () => { n += 1; }; plus(); plus(); return n; }
method(string) partage(s: string) { var t = s; let g = () => { t += "!"; }; g(); return t; }

method main() {
    let n = Noeud { };
    println(n.liste[n.vide()]);
    println(n.liste.indexOf("d" + n.nom)!);
    println(n.table[n.cle()]!);
    n.table[n.cle()] = n.nom + "${n.vide()}";
    println(n.table["x"]!);
    println(n.table.get(n.cle(), "rien"));
    n.liste.insert(n.vide(), "au milieu");
    println(n.liste.slice(0, n.vide() + 1).join(","));
    println(n.liste.contains("c" + n.nom));

    let enfant = Noeud { nom: "enfant", parent: n };
    println(monte(enfant)!.nom);
    weak var faible: Noeud? = enfant;
    let noms = [if (faible != null) "là" else "parti", enfant.nom];
    println(noms.join(" "));
    println("${enfant.parent == faible} ${enfant.parent == n} ${n.parent == faible} ${n.voisin == faible}");

    let formes = n.formes;
    n.formes.push(Forme.Rond(n.oublie()));
    println("${formes.length} ${n.formes.length}");

    println(decrit(Forme.Rond(1.5)) + decrit(Forme.Boite([n.nom, "${n.vide()}"])) + decrit(Forme.Aucune));
    println(nomme("a") + nomme("b"));
    println("${compte()} ${partage("oh")}");

    let vides = [Rien { }, Rien { }];
    println(vides.length);

    let gardees: (() => int)[] = [];
    for (var i = 0; i < 3;) { // sans pas : « continue » mène quand même à la copie de i
        gardees.push(() => i);
        i++;
        if (i == 2) { continue; }
    }
    println(gardees.map(g => g()).map(x => "${x}").join(" "));

    let été = "龥 𝄞 é ? ??/ \u{7F}|\u{1}|".length; // octets de 1 à 4 par caractère, trigraphes du C
    println("龥𝄞é ??/ ${été}");

    let c = Compteur(1);
    c.ajoute(-3);
    c.ajoute(4);
    println("${c.n} ${c.essai(-9)} ${c.essai(9)} ${Compteur(9).n}");
}
