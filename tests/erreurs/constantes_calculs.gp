let ZERO = 0;
let A = 1 / 0; //! division par zéro
let B = 1 / ZERO; //! division par zéro
let C = 5 % (ZERO * 2); //! modulo par zéro
let D = B + 1; // déjà signalé
let E = "abc"[3]; //! indice 3 hors limites (longueur 3)
let F = "abc"[-1]; //! indice -1 hors limites (longueur 3)
let G = JOURS[ZERO - 1]; //! indice -1 hors limites : ceux d'un « string[2] » vont de 0 à 1
let H = JOURS[int(2.5)]; //! indice 2 hors limites (longueur 2)
let I = char(55296); //! 55296 n'est pas le code d'un caractère Unicode
let J = char(ZERO - 1); //! -1 n'est pas le code d'un caractère Unicode
let K = [0; if (true) -1 else 0].length; //! la taille d'un tableau ne peut pas être négative
let L = [0; 1000000000].length; //! un tableau constant contient au plus 16384 valeurs
let M = [0; ZERO - 1].length; //! la taille d'un tableau ne peut pas être négative
let N = JOURS + 1; //! « + » ne s'applique pas à « string[2] » et « int »
let O = ABSENTE; //! nom inconnu « ABSENTE »
let P = Point; //! « Point » est un type, pas une valeur
let Q = this; //! « this » n'existe que dans les méthodes d'un type
let R = Nord; //! nom inconnu « Nord » ; écrivez Direction.Nord
let S = Direction.Ouest; //! l'enum « Direction » n'a pas de cas « Ouest »
let JOURS: string[2] = ["lundi", "mardi"];
struct Point { x: int; }
enum Direction { Nord, Sud }
method main() {}
