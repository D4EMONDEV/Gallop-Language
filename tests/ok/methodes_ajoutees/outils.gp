// Ce que ce fichier ajoute à d'autres types, et ses propres types.
let MOIS: string[3] = ["janvier", "février", "mars"];

method(string) DateTime.nomDuMois() { return "${MOIS[month - 1]} ${year}"; }

private method(string) DateTime.cachee() { return "de outils"; }
method(string) DateTime.montree() { return cachee(); }

method(bool) string.estNombre() { return toInt() != null; }
method(string) string.crie() { return toUpper() + "!"; }

class Compte {
    static let BANQUE = "Gallop";
    static var ouverts: int = 0;
    let nom: string;
    private var solde: int = 10;
    private method(int) secret() { return solde; }
    protected method(int) double2() { return solde * 2; }
    method(int) lis() { return solde; }
    method verse(n: int) { solde += n; }
    static method(string) devise() { return "EUR"; }
}

class Pile<T> {
    private let elements: T[] = [];
    method pose(x: T) { elements.push(x); }
    method(T) prends() { return elements.pop(); }
    method(int) taille() { return elements.length; }
}
