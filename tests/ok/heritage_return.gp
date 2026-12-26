// « return; » au milieu d'un constructeur : l'objet est complet, et bien de sa propre classe.
exception Trop { n: int; }

class Garde { static let MAX = 1; static var tous: Base[] = []; }

class Base {
    var n: int;
    constructor(n: int) {
        this.n = n;
        if (n < 0) { return; }
        this.n = n * 10;
        println("  né ${qui()}");           // l'objet n'est encore qu'une Base
        if (n == 40) { return; }
        if (n == 5) { Garde.tous.push(this); }
    }
    method(string) qui() { return "Base ${n}"; }
    destructor() { println("  fin ${n}"); }
}

class Milieu extends Base {
    var pas: int = 1;
    constructor(n: int) {
        super(n);
        let avant = Base(100 + n);          // disparaît à la sortie
        if (n == 1) { return; }
        pas = 2;
        try {
            if (n == 2) { return; }
            if (n == 3) { throw Trop { n: n }; }
            pas = 3;
        } catch (e: Trop) {
            pas = 30;
            return;
        } finally { pas += 100; }
        for (let i in 1..3) { if (i == 2) { return; } pas = 4; }
    }
    override method(string) qui() { return "Milieu ${n} ${pas}"; }
}

class Bout extends Milieu {
    let nom: string;
    constructor(n: int, nom: string) {
        this.nom = nom;
        super(n);
        if (nom == "") { return; }
        println("  ${qui()}");
    }
    override method(string) qui() { return "${super.qui()} ${nom}"; }
}

class Recu extends Bout { override method(string) qui() { return "Recu " + super.qui(); } }

// Sans rien écrire d'autre : l'objet doit redevenir un Muet après super(...).
class Muet extends Base { var a: int; constructor(n: int) { super(n); a = 7; } override method(string) qui() { return "Muet ${n} ${a}"; } }

class Perdu extends Recu {
    constructor() {
        super(5, "p");
        throw Trop { n: 5 };
    }
    override method(string) qui() { return "Perdu"; }
}

method main() {
    println(Muet(4).qui());
    let m: Base = Muet(5);
    println(m.qui());
    try { println(Perdu().qui()); } catch (e) { println(e); }
    for (let b in Garde.tous) { println("gardé : ${b.qui()} ${match (b) { Perdu => "P"; Recu => "R"; Bout => "B"; Muet => "m"; else => "-"; }}"); }
    Garde.tous = [];

    for (let n in -1..4) {
        let tous: Base[] = [Base(n), Milieu(n), Bout(n, ""), Bout(n, "x"), Recu(n, "")];
        for (let b in tous) {
            println(b.qui() + " " + match (b) { Recu => "R"; Bout(x) => "B${x.nom}"; Milieu => "M"; else => "-"; });
        }
    }
}
