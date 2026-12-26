// D'où une erreur peut sortir. Chaque méthode n'en a qu'une seule source : si le compilateur l'oublie, « jamais » s'affiche.
exception Vide { }
exception Autre { }

class Objet {
    let nom: string;
    method(string) toString() { if (nom == "") { throw Vide { }; } return nom; }
}
struct Paire { a: int; b: int = lancer(1); }
class Defaut { let a: int = lancer(2); }
class Construit {
    let a: int = lancer(3);
    let b: int;
    constructor() { b = 1; }
}
class Garde {
    let nom: string;
    static var dernier: Garde? = null;
    constructor(nom: string) {
        this.nom = nom + "!";
        Garde.dernier = this;       // l'objet survit à l'échec de son constructeur
        throw Vide { };
    }
}
interface Forme { method(int) aire(); }
class Carre implements Forme { method(int) aire() { throw Vide { }; } }
class Rond implements Forme { method(int) aire() { return 3; } }
struct Compteur { n: int = 0; method compter() { n += 1; if (n == 2) { throw Vide { }; } } }

method(int) lancer(n: int) { throw Vide { }; }
method(int) parChamp() { return Paire { a: 1 }.a; }
method(int) parDefaut() { return Defaut { }.a; }
method(int) parConstructeur() { return Construit().b; }
method(string) parTexte(o: Objet) { return "${o}"; }
method(string) parContenu(o: Objet) { return "${[o]}"; }
method(int) parInterface(f: Forme) { return f.aire(); }
method(int) parFonction(f: () => int) { return f(); }
method(int) parElement(t: int[]) { return t.map(x => lancer(x)).length; }
method parAutre() { try { throw Vide { }; } catch (e: Autre) { println("jamais"); } }
method parRelance() { try { throw Vide { }; } catch (e) { throw e; } }
method parFinally() { try { println("  corps"); } finally { throw Vide { }; } }
method sansRisque() { try { throw Vide { }; } catch (e) { } }

method essai(nom: string, action: () => void) {
    try {
        action();
        println("${nom} : passe");
    } catch (e) { println("${nom} : ${e}"); }
}

method(string) texteRemplace(n: int) {
    try { return "texte ${n}"; } finally { if (n > 0) { throw Autre { }; } }
}
method(Objet) rendLocal() {
    let o = Objet { nom: "local" };
    try { return o; } finally { println("  encore là : ${o.nom}"); }
}
method(Objet) rendInterieur() {
    try { let o = Objet { nom: "intérieur" }; return o; } finally { println("  parti"); }
}

method main() {
    essai("champ", () => { parChamp(); println("jamais"); });
    essai("défaut", () => { parDefaut(); println("jamais"); });
    essai("constructeur", () => { parConstructeur(); println("jamais"); });
    essai("texte", () => { let s = parTexte(Objet { nom: "" }); println("jamais"); });
    essai("texte seul", () => { let s = "${Objet { nom: "" }}"; println("jamais"); });
    essai("contenu", () => { let s = parContenu(Objet { nom: "" }); println("jamais"); });
    essai("interface", () => { println(parInterface(Rond { })); parInterface(Carre { }); println("jamais"); });
    essai("fonction", () => { parFonction(() => lancer(4)); println("jamais"); });
    essai("élément", () => { println(parElement([])); parElement([1]); println("jamais"); });
    essai("autre", () => { parAutre(); println("jamais"); });
    essai("relance", () => { parRelance(); println("jamais"); });
    essai("finally", () => { parFinally(); println("jamais"); });
    essai("rien", () => sansRisque());

    // Une fonction créée dans un « try » peut être appelée ailleurs.
    var plusTard = () => println("jamais");
    try { plusTard = () => { throw Autre { }; }; } catch (e) { println("jamais"); }
    essai("plus tard", () => { plusTard(); println("jamais"); });

    // Ce qu'une méthode de struct a changé avant son erreur reste changé, où que soit rangée la struct.
    let t = [Compteur { }];
    var seul = Compteur { };
    for (let i in 1..3) {
        try { t[0].compter(); println("compté"); } catch (e) { println("arrêté à ${t[0].n}"); }
        try { seul.compter(); } catch (e) { println("de même à ${seul.n}"); }
    }

    for (let n in [0, 1]) { essai("remplacé", () => println(texteRemplace(n))); }
    println(rendLocal());
    println(rendInterieur());
    essai("gardé", () => { Garde("a"); println("jamais"); });
    println(Garde.dernier?.nom ?? "perdu");
}
