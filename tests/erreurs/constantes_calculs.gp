let ZERO = 0;
let A = 1 / 0; //! On ne peut pas diviser par zéro. Pourquoi : une division par 0 n'a pas de résultat.
let B = 1 / ZERO; //! On ne peut pas diviser par zéro. Pourquoi : une division par 0 n'a pas de résultat.
let C = 5 % (ZERO * 2); //! On ne peut pas diviser par zéro. Pourquoi : le reste d'une division par 0 n'existe pas.
let D = B + 1; // déjà signalé
let E = "abc"[3]; //! La place 3 n'existe pas : il y a 3 éléments, de 0 à 2.
let F = "abc"[-1]; //! Il n'y a pas de place -1 : la première est 0. Solution : pour le dernier, écris « "abc".last() ».
let G = JOURS[ZERO - 1]; //! La place -1 n'existe pas : celles d'un « string[2] » vont de 0 à 1.
let H = JOURS[int(2.5)]; //! La place 2 n'existe pas : il y a 2 éléments, de 0 à 1.
let I = char(55296); //! 55296 n'est pas le numéro d'un caractère Unicode.
let J = char(ZERO - 1); //! -1 n'est pas le numéro d'un caractère Unicode.
let K = [0; if (true) -1 else 0].length; //! La taille d'un tableau ne peut pas être négative.
let L = [0; 1000000000].length; //! Un tableau constant contient au plus 16384 valeurs.
let M = [0; ZERO - 1].length; //! La taille d'un tableau ne peut pas être négative.
let N = JOURS + 1; //! « + » ne s'applique pas à un « string[2] » et un « int ».
let O = ABSENTE; //! Je ne connais pas le nom « ABSENTE ».
let P = Point; //! « Point » est un type, pas une valeur.
let Q = this; //! « this » n'existe que dans les méthodes d'un type.
let R = Nord; //! Je ne connais pas le nom « Nord ». Solution : écris « Direction.Nord ».
let S = Direction.Ouest; //! L'enum « Direction » n'a pas de cas « Ouest ».
let JOURS: string[2] = ["lundi", "mardi"];
struct Point { x: int; }
enum Direction { Nord, Sud }
method main() {}
