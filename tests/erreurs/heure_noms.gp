// L'heure n'est pas connue avant de lancer le programme ; et ces noms sont pris.
let DEBUT = clock(); //! elle ne peut pas appeler « clock »
let JOUR = now().day; //! elle ne peut pas appeler « now »
class A { static var t: DateTime? = now(); } //! elle ne peut pas appeler « now »
class B { static let T = DateTime { year: 1 }; } //! une constante ne contient ni objet ni struct, pas même « DateTime »
let clock = 3; //! « clock » est une méthode intégrée et ne peut pas être redéfinie
method now() {} //! « now » est une méthode intégrée et ne peut pas être redéfinie
class Chat {
    method readLine() {} //! « readLine » est une méthode intégrée et ne peut pas être redéfinie
    method sleep() {}
}
