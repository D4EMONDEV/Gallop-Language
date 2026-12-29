// L'heure n'est pas connue avant de lancer le programme ; et ces noms sont pris.
let DEBUT = clock(); //! Une constante ne peut pas appeler « clock ». Pourquoi : elle est calculée avant de lancer le programme.
let JOUR = now().day; //! Une constante ne peut pas appeler « now ». Pourquoi : elle est calculée avant de lancer le programme.
class A { static var t: DateTime? = now(); } //! La valeur de départ d'un « static var » ne peut pas appeler « now ». Pourquoi : elle est calculée avant de lancer le programme.
class B { static let T = DateTime { year: 1 }; } //! Une constante ne contient ni objet ni struct, pas même « DateTime ».
let clock = 3; //! « clock » est déjà une méthode de Gallop. Solution : choisis un autre nom.
method now() {} //! « now » est déjà une méthode de Gallop. Solution : choisis un autre nom.
class Chat {
    method readLine() {} //! « readLine » est déjà une méthode de Gallop. Solution : choisis un autre nom.
    method sleep() {}
}
