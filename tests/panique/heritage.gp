//! heritage.gp:8:21 « z » est appelée sur un objet « Base » dont la création a échoué.
// La part de Base est complète, mais plus rien n'écrit z() quand son destructeur l'appelle.
exception Rate { }

abstract class Base {
    let nom: string;
    constructor(nom: string) { this.nom = nom; }
    abstract method z();
    destructor() { z(); }
}

class Bout extends Base {
    constructor() {
        super("a");
        throw Rate { };
    }
    override method z() { println("z de ${nom}"); }
}

class Fini extends Base { override method z() { println("fini ${nom}"); } }

method main() {
    if (true) { let f = Fini("b"); println(f.nom); }
    try { let b = Bout(); b.z(); } catch (e) { println("jamais"); }
}
