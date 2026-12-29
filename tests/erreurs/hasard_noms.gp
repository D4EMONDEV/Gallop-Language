// Une constante est connue avant le lancement, donc jamais tirée au hasard ; et ces noms sont pris.
let DE = random(1..6); //! Une constante ne peut pas appeler « random ». Pourquoi : elle est calculée avant de lancer le programme.
let DES: int[2] = [random(1..6); 2]; //! Une constante ne peut pas appeler « random ». Pourquoi : elle est calculée avant de lancer le programme.
let PART = random() * 2.0; //! Une constante ne peut pas appeler « random ». Pourquoi : elle est calculée avant de lancer le programme.
class Jeu { static var n: int = random(1..3); } //! La valeur de départ d'un « static var » ne peut pas appeler « random ». Pourquoi : elle est calculée avant de lancer le programme.
let random = 3; //! « random » est déjà une méthode de Gallop. Solution : choisis un autre nom.
method seedRandom(n: int) {} //! « seedRandom » est déjà une méthode de Gallop. Solution : choisis un autre nom.
class Sac {
    method(int) random() { return 1; } //! « random » est déjà une méthode de Gallop. Solution : choisis un autre nom.
    method shuffle() {}
    method(int) pick() { return 1; }
}
