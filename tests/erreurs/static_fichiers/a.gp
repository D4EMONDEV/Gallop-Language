import static_fichiers.c;
class Commun { static let X = 1; static method f() {} }
class Compte {
    private static let CACHE = Loin.Y;
    static let FAUX: string = Loin.Y; //! constante « FAUX » : « string » attendu, « int » reçu
}
