// Une constante connaît PI, mais n'appelle rien.
let TOUR = 2 * PI;
let RACINE = sqrt(2.0); //! elle ne peut pas appeler « sqrt »
let FONCTION = sqrt; //! « sqrt » est une méthode ; une constante ne contient pas de fonction
let ENTIER: int = PI; //! « int » attendu, « double » reçu
class A { static var debut: int = max(1, 2); } //! elle ne peut pas appeler « max »
method f(x: int) {
    match (x) { PI => {} else => {} } //! « PI » n'en est pas une
    PI = 3; //! on ne peut pas affecter une valeur à cette expression
}
