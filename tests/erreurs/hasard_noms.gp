// Une constante est connue avant le lancement, donc jamais tirée au hasard ; et ces noms sont pris.
let DE = random(1..6); //! elle ne peut pas appeler « random »
let DES: int[2] = [random(1..6); 2]; //! elle ne peut pas appeler « random »
let PART = random() * 2.0; //! elle ne peut pas appeler « random »
class Jeu { static var n: int = random(1..3); } //! elle ne peut pas appeler « random »
let random = 3; //! « random » est une méthode intégrée et ne peut pas être redéfinie
method seedRandom(n: int) {} //! « seedRandom » est une méthode intégrée et ne peut pas être redéfinie
class Sac {
    method(int) random() { return 1; } //! « random » est une méthode intégrée et ne peut pas être redéfinie
    method shuffle() {}
    method(int) pick() { return 1; }
}
