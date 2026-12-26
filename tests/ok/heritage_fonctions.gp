// Des fonctions écrites dans le constructeur d'une classe qui a une famille : ce qu'elles renvoient n'est pas l'affaire du constructeur.
exception Panne { n: int; }

struct Paire { a: int; b: string; }

abstract class Base {
    let nom: string;
    var bilan: () => Paire = () => { risque(9); return Paire { a: 1, b: "base" }; };

    constructor(nom: string) {
        this.nom = nom;
        let salue = () => { if (nom == "") { return; } println("base ${nom}"); };
        salue();
        let moitie = (x: int) => { risque(x); return x / 2.0; };
        println(moitie(1));
        try { println(moitie(5)); } catch (e: Panne) { println("base, panne ${e.n}"); }
    }
}

class Fille extends Base {
    let f: (int) => int;
    let texte: (int) => string;

    constructor(n: int) {
        super("fille ${n}");
        f = x => { if (x > 2) { throw Panne { n: x }; } return x; };
        texte = x => { risque(x); return "texte ${x} ${n}"; };
        let g = (x: int) => { risque(x); if (x == 0) { return; } println("g ${x}"); };
        g(0);
        g(1);
        g(n);
    }
}

method risque(n: int) { if (n > 2) { throw Panne { n: n }; } }

method essaie(f: () => void) {
    try { f(); } catch (e: Panne) { println("panne ${e.n}"); }
}

method main() {
    let b = Fille(2);
    println("${b.f(2)} ${b.texte(1)}");
    essaie(() => { b.f(3); });
    essaie(() => println(b.texte(4)));
    essaie(() => println(b.bilan().b));
    essaie(() => { Fille(7); });
}
