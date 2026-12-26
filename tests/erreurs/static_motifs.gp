class Joueur {
    static let MAX = 4;
    static let NOM = "a";
    private static let CACHE = 2;
    static var total: int = 0;
    static method test() {
        match (3) {
            MAX => {}
            CACHE => {}
            4 => {} //! ce cas est déjà traité plus haut
            total => {} //! un motif sur « int » est une valeur ou une constante ; « total » n'en est pas une
            NOM => {} //! ce motif est de type « string », mais la valeur examinée est de type « int »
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
            Sens.Nord => {} //! ce cas est déjà traité plus haut
            Sud => {}
        }
        match (this) { //! ce « match » ne traite pas : Sud
            Sens.DEPART => {}
        }
    }
}
class Cachee {
    static let MAX = 4;
    static method test(MAX: int) {
        match (3) { MAX => {} else => {} } //! « MAX » n'en est pas une
    }
}
method main() {
    match (3) {
        Joueur.MAX => {}
        4 => {} //! ce cas est déjà traité plus haut
        Joueur.total => {} //! un motif sur « int » est une valeur ou une constante ; « Joueur.total » n'en est pas une
        Joueur.CACHE => {} //! « CACHE » est « private »
        Joueur.rien => {} //! « Joueur.rien » n'en est pas une
        MAX => {} //! « MAX » n'en est pas une ; écrivez Joueur.MAX
        else => {}
    }
    match (Sens.Sud) { Joueur.MAX => {} else => {} } //! ce motif est de type « int », mais la valeur examinée est de type « Sens »
}
