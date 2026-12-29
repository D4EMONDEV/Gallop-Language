class Joueur {
    static let MAX = 4;
    static let NOM = "a";
    private static let CACHE = 2;
    static var total: int = 0;
    static method test() {
        match (3) {
            MAX => {}
            CACHE => {}
            4 => {} //! Ce cas est déjà traité plus haut.
            total => {} //! Ici, un cas est une valeur de type « int » ou une constante, et « total » n'en est pas une.
            NOM => {} //! Ce cas est de type « string », mais la valeur examinée est de type « int ».
            else => {}
        }
    }
}
enum Sens {
    Nord, Sud
    static let DEPART = Sens.Nord;
    method test() {
        match (this) {
            DEPART => {}
            Sens.Nord => {} //! Ce cas est déjà traité plus haut.
            Sud => {}
        }
        match (this) { //! Ce « match » oublie : Sud. Solution : ajoute ces cas, ou « else ».
            Sens.DEPART => {}
        }
    }
}
class Cachee {
    static let MAX = 4;
    static method test(MAX: int) {
        match (3) { MAX => {} else => {} } //! Ici, un cas est une valeur de type « int » ou une constante, et « MAX » n'en est pas une.
    }
}
method main() {
    match (3) {
        Joueur.MAX => {}
        4 => {} //! Ce cas est déjà traité plus haut.
        Joueur.total => {} //! Ici, un cas est une valeur de type « int » ou une constante, et « Joueur.total » n'en est pas une.
        Joueur.CACHE => {} //! « CACHE » est « private » : seules les méthodes de « Joueur » peuvent s'en servir.
        Joueur.rien => {} //! Ici, un cas est une valeur de type « int » ou une constante, et « Joueur.rien » n'en est pas une.
        MAX => {} //! Ici, un cas est une valeur de type « int » ou une constante, et « MAX » n'en est pas une. Solution : écris « Joueur.MAX ».
        else => {}
    }
    match (Sens.Sud) { Joueur.MAX => {} else => {} } //! Ce cas est de type « int », mais la valeur examinée est de type « Sens ».
}
