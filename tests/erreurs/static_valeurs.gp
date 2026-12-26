let GLOBAL = 2 + Compte.total; //! une constante est calculée avant de lancer le programme : elle ne peut pas utiliser « total », qui peut changer
let BON = Compte.MAX * 2;
struct Point { x: int; }
enum Forme { Rond(r: int), Vide }
class Compte {
    static let MAX = 4;
    static let BOUCLE = Compte.AUTRE;
    static let AUTRE = BOUCLE + 1; //! « BOUCLE » se calcule à partir d'elle-même
    static let liste: int[] = []; //! « int[] » est un tableau extensible ; dans une constante, sa taille est fixe : int[3], ou sans type, let NOM = [...], et elle est comptée ; un « static var » peut en contenir
    static let table: int[string] = []; //! pas « int[string] » ; un « static var » peut en contenir
    static let rien: int? = null; //! une constante a toujours une valeur
    static let copie = total; //! une constante est calculée avant de lancer le programme : elle ne peut pas utiliser « total », qui peut changer
    static var total: int = lire(); //! la valeur de départ d'un « static var » est calculée avant de lancer le programme : elle ne peut pas appeler « lire »
    static var a: int = Compte.lire(); //! elle ne peut pas appeler « lire »
    static var b: int = total + 1; //! elle ne peut pas utiliser « total », qui peut changer
    static var c: Compte = Compte { }; //! la valeur de départ d'un « static var » ne contient ni objet ni struct, pas même « Compte » ; partez de null, avec le type « Compte? »
    static var d: Point? = Point { x: 1 }; //! ne contient ni objet ni struct, pas même « Point »
    static var e: Forme = Forme.Rond(2); //! « Rond » transporte des données ; la valeur de départ d'un « static var » ne contient qu'un cas sans données
    static var f: (int) => int = x => x; //! la valeur de départ d'un « static var » ne contient pas de fonction ; écrivez une méthode
    static var g: (() => int)? = lire; //! « lire » est une méthode ; la valeur de départ d'un « static var » ne contient pas de fonction
    static var h: int[] = [1, lire()]; //! elle ne peut pas appeler « lire »
    static var i: int[string] = ["a": 1, "b": lire()]; //! elle ne peut pas appeler « lire »
    static method(int) lire() { return 1; }
}
method main() {}
