import static_fichiers.c;
class Commun { static let X = 1; static method f() {} }
class Compte {
    private static let CACHE = Loin.Y;
    static let FAUX: string = Loin.Y; //! Pour la constante « FAUX », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
}
