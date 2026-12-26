import static_fichiers.trace;

class Banque {
    static let PLAFOND = Trace.CENT * 10;
    static let TAILLE = 3;
    static var solde: int = TAILLE - 3;
    static var trace: Trace? = null;
    private static var secret: string = "coffre";
    static method verse(x: int) { solde += x; }
    static method(string) nom() { return secret; }
}

method(int) total(x: int) { return Banque.solde * x; }
