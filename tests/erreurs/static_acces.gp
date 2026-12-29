class Joueur {
    static let MAX = 4;
    static let NOMS: string[2] = ["a", "b"];
    static var total: int = 0;
    let nom: string = "a";
    method parle() {}
    static method compte() {}
}
struct Point {
    x: int;
    static method(Point) zero() { return Point { x: 0 }; }
}
interface Animal { method cri(); }
enum Sens { Nord, Sud  method tourne() {}  static let DEPART = Sens.Nord; }
method main() {
    Joueur.MAX = 3; //! Tu ne peux plus changer « Joueur.MAX » : il est déclaré avec « let ».
    Joueur.MAX++; //! Tu ne peux plus changer « Joueur.MAX » : il est déclaré avec « let ».
    Joueur.NOMS[0] = "c"; //! Tu ne peux plus changer « Joueur.NOMS » : il est déclaré avec « let ».
    Joueur.NOMS.sort(); //! « sort » modifie le tableau, mais « Joueur.NOMS » est une constante.
    println(Joueur.nom); //! « nom » n'est pas « static » : chaque « Joueur » a le sien. Solution : écris « objet.nom ».
    Joueur.parle(); //! « parle » n'est pas « static » : elle s'appelle sur un « Joueur ». Solution : écris « objet.parle ».
    println(Joueur.rien); //! « Joueur » n'a pas de membre « static » « rien ».
    Joueur.rien(); //! « Joueur » n'a pas de membre « static » « rien ».
    println(Point.x); //! « x » n'est pas « static » : chaque « Point » a le sien. Solution : écris « objet.x ».
    println(Animal.cri); //! « cri » n'est pas « static » : elle s'appelle sur un « Animal ». Solution : écris « objet.cri ».
    Point.zero().x = 3; //! Tu changes ici une copie, qui disparaît aussitôt. Solution : range d'abord le résultat dans une « var ».
    Sens.tourne(); //! « tourne » est une méthode : elle s'appelle sur une valeur. Solution : écris « Sens.Nord.tourne(...) ».
    println(Sens.OUEST); //! L'enum « Sens » n'a pas de cas « OUEST ».
    Sens.DEPART(); //! Cette valeur de type « Sens » n'est pas une fonction : on ne peut pas l'appeler.
    Joueur.compte = null; //! On ne peut pas donner une valeur à ceci.
    Joueur.compte(3); //! « compte() » n'attend aucun argument, et tu en donnes 1.
}
