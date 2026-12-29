let A = B + 1;
let B = C;
let C = A; //! « A » se calcule à partir d'elle-même.
let D = D; //! « D » se calcule à partir d'elle-même.
let E: int[F] = [1, 2];
let F = E.length; //! « E » se calcule à partir d'elle-même.
let G = f(1); //! Une constante ne peut pas appeler « f ». Pourquoi : elle est calculée avant de lancer le programme.
let H = readLine(); //! Une constante ne peut pas appeler « readLine ». Pourquoi : elle est calculée avant de lancer le programme.
let I = "a".toUpper(); //! Une constante ne peut pas appeler « toUpper ». Pourquoi : elle est calculée avant de lancer le programme.
let J = f; //! « f » est une méthode, et une constante ne contient pas de fonction.
let K = println; //! « println » est une méthode, et une constante ne contient pas de fonction.
let L = x => x + 1; //! Une constante ne contient pas de fonction. Solution : écris une méthode.
let M = (x: int) => { return x; }; //! Une constante ne contient pas de fonction. Solution : écris une méthode.
let N = [1, 2][0](3); //! Une constante ne peut pas appeler de fonction. Pourquoi : elle est calculée avant de lancer le programme.
let O = ["a": 1]; //! Une constante ne peut pas contenir de dictionnaire, qui peut changer. Pourquoi : elle est calculée avant de lancer le programme.
let P = match (1) { else => 2; }; //! Une constante ne peut pas utiliser « match ». Pourquoi : elle est calculée avant de lancer le programme. Solution : écris « if (condition) a else b ».
let Q = [1, [Point { x: 1 }.x][0]]; //! Une constante ne contient ni objet ni struct, pas même « Point ».
let R = Objet(1); //! Une constante ne contient ni objet ni struct, pas même « Objet ».
struct Point { x: int; }
class Objet { constructor(x: int) {} }
method(int) f(x: int) { return x; }
method main() {}
