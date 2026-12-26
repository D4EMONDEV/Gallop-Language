method(string) DateTime.jourEtMois() { return "${day}/${month}"; }
private method(string) DateTime.cachee() { return "x"; }
method(string) string.crie() { return toUpper() + "!"; }

class Compte {
    static let NOM = "compte";
    private static let TAUX = 5;
    private var solde: int = 3;
    var nom: string = "c";
    private method(int) moitie() { return solde / 2; }
    protected method(int) triple() { return solde * 3; }
    private static method(int) calcule() { return 4; }
}
