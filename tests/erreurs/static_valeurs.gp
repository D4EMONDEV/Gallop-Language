let GLOBAL = 2 + Compte.total; //! Une constante ne peut pas utiliser « total », qui peut changer. Pourquoi : elle est calculée avant de lancer le programme.
let BON = Compte.MAX * 2;
struct Point { x: int; }
enum Forme { Rond(r: int), Vide }
class Compte {
    static let MAX = 4;
    static let BOUCLE = Compte.AUTRE;
    static let AUTRE = BOUCLE + 1; //! « BOUCLE » se calcule à partir d'elle-même.
    static let liste: int[] = []; //! « int[] » est un tableau extensible, et une constante a une taille fixe. Solution : écris « int[3] », ou retire le type, et je compterai ; un « static var » peut en contenir.
    static let table: int[string] = []; //! Une constante ne contient pas de « int[string] ». Pourquoi : c'est un nombre, un texte, un char, un bool, une suite, un cas d'enum sans données ou un tableau de taille fixe de ces valeurs ; un « static var » peut en contenir.
    static let rien: int? = null; //! Une constante a toujours une valeur : son type ne peut pas être « int? ».
    static let copie = total; //! Une constante ne peut pas utiliser « total », qui peut changer. Pourquoi : elle est calculée avant de lancer le programme.
    static var total: int = lire(); //! La valeur de départ d'un « static var » ne peut pas appeler « lire ». Pourquoi : elle est calculée avant de lancer le programme.
    static var a: int = Compte.lire(); //! La valeur de départ d'un « static var » ne peut pas appeler « lire ». Pourquoi : elle est calculée avant de lancer le programme.
    static var b: int = total + 1; //! La valeur de départ d'un « static var » ne peut pas utiliser « total », qui peut changer. Pourquoi : elle est calculée avant de lancer le programme.
    static var c: Compte = Compte { }; //! La valeur de départ d'un « static var » ne contient ni objet ni struct, pas même « Compte ». Solution : pars de null, avec le type « Compte? ».
    static var d: Point? = Point { x: 1 }; //! La valeur de départ d'un « static var » ne contient ni objet ni struct, pas même « Point ». Solution : pars de null, avec le type « Point? ».
    static var e: Forme = Forme.Rond(2); //! « Rond » transporte des données, et la valeur de départ d'un « static var » ne contient qu'un cas sans données.
    static var f: (int) => int = x => x; //! La valeur de départ d'un « static var » ne contient pas de fonction. Solution : écris une méthode.
    static var g: (() => int)? = lire; //! « lire » est une méthode, et la valeur de départ d'un « static var » ne contient pas de fonction.
    static var h: int[] = [1, lire()]; //! La valeur de départ d'un « static var » ne peut pas appeler « lire ». Pourquoi : elle est calculée avant de lancer le programme.
    static var i: int[string] = ["a": 1, "b": lire()]; //! La valeur de départ d'un « static var » ne peut pas appeler « lire ». Pourquoi : elle est calculée avant de lancer le programme.
    static method(int) lire() { return 1; }
}
method main() {}
