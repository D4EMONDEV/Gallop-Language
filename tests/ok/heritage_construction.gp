// Un objet à moitié construit reste un objet de la classe parente : ses méthodes ne voient jamais un champ sans valeur.
exception Rate { ou: string; }

class Registre {
    static var vus: Base[] = [];
    static var suivi: string = "";
}

class Trace {
    let nom: string;
    destructor() { println("  - ${nom}"); }
}

class Base {
    let base: Trace;
    protected var etape: int = 0;
    constructor(mode: int) {
        base = Trace { nom: "base" };
        if (mode == 1) { throw Rate { ou: "Base" }; }
        println("  qui() pendant Base : ${qui()}");
        if (mode == 2) { Registre.vus.push(this); }
        etape = 1;
    }
    method(string) qui() { return "Base"; }
    method(string) toString() { return "<${qui()} ${etape}>"; }
    destructor() { println("  destructeur Base (${qui()})"); }
}

class Milieu extends Base {
    let milieu: Trace;
    constructor(mode: int) {
        milieu = Trace { nom: "milieu" };
        if (mode == 3) { throw Rate { ou: "Milieu avant super" }; }
        super(mode);
        etape = 2;
        println("  qui() pendant Milieu : ${qui()}");
        if (mode == 4 || mode == 2) { throw Rate { ou: "Milieu après super" }; }
        if (mode == 5) { Registre.vus.push(this); }
    }
    override method(string) qui() { return "Milieu"; }
    destructor() { println("  destructeur Milieu (${qui()})"); }
}

class Bout extends Milieu {
    let bout: Trace;
    let rappel: () => string;
    constructor(mode: int) {
        super(mode);
        bout = Trace { nom: "bout" };
        rappel = () => "bout ${mode}";
        etape = 3;
        let f = () => qui();
        println("  par une fonction : ${f()}");
        if (mode == 5 || mode == 6) { throw Rate { ou: "Bout" }; }
    }
    override method(string) qui() { return "Bout(${super.qui()})"; }
    destructor() { println("  destructeur Bout (${qui()})"); }
}

method main() {
    for (let mode in 0..6) {
        println("mode ${mode}");
        try {
            let b = Bout(mode);
            println("  fait : ${b} ${b.rappel()}");
        } catch (e: Rate) {
            println("  raté : ${e.ou}");
        }
        for (let v in Registre.vus) { println("  gardé : ${v} ${match (v) { Bout => "bout"; Milieu => "milieu"; else => "base"; }}"); }
        Registre.vus = [];
    }
}
