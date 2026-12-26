// Une valeur seulement lue n'est pas comptée une fois de plus : elle doit quand même vivre aussi longtemps qu'on s'en sert.
class Piece { let nom: string; destructor() { println("adieu ${nom}"); } }
class Boite {
    var piece: Piece;
    let fixe: Piece;
    var suite: Boite? = null;
    var fait: () => void = () => { };

    method(string) change(p: Piece) {
        let avant = piece;              // « piece » est « var » : elle peut disparaître pendant qu'on la tient
        piece = p;
        return "${avant.nom} -> ${piece.nom}";
    }

    method(int) disparais(b: Boite) {   // l'appelant n'a plus que « suite »
        b.suite = null;
        return fixe.nom.length + piece.nom.length;
    }
}
class Lien { weak var vers: Piece? = null; let nom: string; }
enum Forme { Rond(p: Piece), Vide }

method(string) vide(t: Piece[]) {
    let premier = t[0];
    t.clear();
    return premier.nom;
}

method(string) remplace(b: Boite) {
    let f = b.fixe;
    let g = b.piece;
    b.piece = Piece { nom: "neuve" };
    return "${f.nom} ${g.nom}";
}

method(string) dansMatch(f: Forme) {
    var g = f;
    match (g) {
        Rond(p) => { g = Forme.Vide; return "rond ${p.nom}"; }
        Vide => return "vide";
    }
}

method main() {
    println(vide([Piece { nom: "tableau" }]));
    let b = Boite { piece: Piece { nom: "un" }, fixe: Piece { nom: "fixe" } };
    println(b.change(Piece { nom: "deux" }));
    println(remplace(b));
    b.suite = Boite { piece: Piece { nom: "trois" }, fixe: Piece { nom: "quatre" } };
    println(b.suite!.disparais(b));
    println(dansMatch(Forme.Rond(Piece { nom: "cercle" })));

    var x = Piece { nom: "x" };
    let y = x;                          // « x » change ensuite
    x = Piece { nom: "z" };
    println("${y.nom} ${x.nom}");

    // Une fonction qui se remplace elle-même pendant qu'elle travaille.
    let p = Piece { nom: "prise" };
    b.fait = () => { b.fait = () => { }; println("encore ${p.nom}"); };
    b.fait();

    // Un champ « let » d'un objet que seul un appel tenait.
    let nom = (() => Boite { piece: Piece { nom: "a" }, fixe: Piece { nom: "b" } })().fixe.nom;
    println(nom);
    let garde = (() => Boite { piece: Piece { nom: "c" }, fixe: Piece { nom: "d" } })().fixe;
    println(garde.nom);

    // Une référence faible, elle, ne garde rien : la variable doit la retenir.
    var cible: Piece? = Piece { nom: "cible" };
    let lien = Lien { nom: "lien", vers: cible };
    if (true) {
        let vue = lien.vers;
        cible = null;
        println("${lien.nom} vers ${vue?.nom ?? "rien"}");
    }
    println(lien.vers == null);

    let t = [Piece { nom: "t0" }, Piece { nom: "t1" }];
    for (let q in t) { if (t.length > 1) { t.removeAt(0); } println(q.nom); break; }

    // Des textes connus d'avance, collés ou comparés.
    let mot = "gal" + "lop";
    println("${1}${"-"}${mot}${""}!" == "1-gallop!");
    println("${"tout"} ${"connu"} ${'!'} ${42} ${true}");
    println(mot == "gallop" && mot != "galop" && "" == "" && "a\0b" != "a" && !("é" == "e"));
    println("fin");
}
