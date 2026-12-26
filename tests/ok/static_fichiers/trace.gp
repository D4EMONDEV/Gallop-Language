import static_fichiers.banque;

class Trace {
    static let CENT = 100;
    static var derniere: Trace? = null;
    let nom: string;
    constructor(nom: string) { this.nom = nom; }
    destructor() { println("fin de ${nom}, solde ${Banque.solde}"); }
}
