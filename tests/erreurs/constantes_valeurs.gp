let A = B + 1;
let B = C;
let C = A; //! « A » se calcule à partir d'elle-même
let D = D; //! « D » se calcule à partir d'elle-même
let E: int[F] = [1, 2];
let F = E.length; //! « E » se calcule à partir d'elle-même
let G = f(1); //! une constante est calculée avant de lancer le programme : elle ne peut pas appeler « f »
let H = readLine(); //! elle ne peut pas appeler « readLine »
let I = "a".toUpper(); //! elle ne peut pas appeler « toUpper »
let J = f; //! « f » est une méthode ; une constante ne contient pas de fonction
let K = println; //! « println » est une méthode ; une constante ne contient pas de fonction
let L = x => x + 1; //! une constante ne contient pas de fonction ; écrivez une méthode
let M = (x: int) => { return x; }; //! une constante ne contient pas de fonction ; écrivez une méthode
let N = [1, 2][0](3); //! elle ne peut pas appeler de fonction
let O = ["a": 1]; //! elle ne peut pas contenir de dictionnaire, qui peut changer
let P = match (1) { else => 2; }; //! elle ne peut pas utiliser « match » ; écrivez if (condition) a else b
let Q = [1, [Point { x: 1 }.x][0]]; //! une constante ne contient ni objet ni struct, pas même « Point »
let R = Objet(1); //! une constante ne contient ni objet ni struct, pas même « Objet »
struct Point { x: int; }
class Objet { constructor(x: int) {} }
method(int) f(x: int) { return x; }
method main() {}
