// Une constante connaît PI, mais n'appelle rien.
let TOUR = 2 * PI;
let RACINE = sqrt(2.0); //! Une constante ne peut pas appeler « sqrt ». Pourquoi : elle est calculée avant de lancer le programme.
let FONCTION = sqrt; //! « sqrt » est une méthode, et une constante ne contient pas de fonction.
let ENTIER: int = PI; //! Pour la constante « ENTIER », j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
class A { static var debut: int = max(1, 2); } //! La valeur de départ d'un « static var » ne peut pas appeler « max ». Pourquoi : elle est calculée avant de lancer le programme.
method f(x: int) {
    match (x) { PI => {} else => {} } //! Ici, un cas est une valeur de type « int » ou une constante, et « PI » n'en est pas une.
    PI = 3; //! On ne peut pas donner une valeur à ceci.
}
