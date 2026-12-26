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
    Joueur.MAX = 3; //! « Joueur.MAX » est déclaré avec « let » et n'est pas modifiable
    Joueur.MAX++; //! « Joueur.MAX » est déclaré avec « let »
    Joueur.NOMS[0] = "c"; //! « Joueur.NOMS » est déclaré avec « let »
    Joueur.NOMS.sort(); //! « sort » modifie le tableau, mais « Joueur.NOMS » est une constante
    println(Joueur.nom); //! « nom » n'est pas « static » : chaque « Joueur » a le sien ; écrivez objet.nom
    Joueur.parle(); //! « parle » n'est pas « static » : elle s'appelle sur un « Joueur » ; écrivez objet.parle
    println(Joueur.rien); //! « Joueur » n'a pas de membre « static » « rien »
    Joueur.rien(); //! « Joueur » n'a pas de membre « static » « rien »
    println(Point.x); //! « x » n'est pas « static » : chaque « Point » a le sien ; écrivez objet.x
    println(Animal.cri); //! « cri » n'est pas « static » : elle s'appelle sur un « Animal »
    Point.zero().x = 3; //! affectation dans une copie temporaire
    Sens.tourne(); //! « tourne » est une méthode ; appelez-la sur une valeur : Sens.Nord.tourne(...)
    println(Sens.OUEST); //! l'enum « Sens » n'a pas de cas « OUEST »
    Sens.DEPART(); //! une valeur de type « Sens » n'est pas une fonction et ne peut pas être appelée
    Joueur.compte = null; //! on ne peut pas affecter une valeur à cette expression
    Joueur.compte(3); //! « compte() » attend 0 argument, 1 reçu
}
