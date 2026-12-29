// De même en dehors des méthodes.
function carre(x) { return x * x; } //! Une méthode commence par « method ». Solution : écris « method carre(...) { ... } », ou « method(TYPE) carre(...) { ... } » si elle donne une valeur.
int cube(int x) { return x * x * x; } //! Une méthode commence par « method ». Solution : écris « method(int) cube(...) { ... } ».
void rien() { } //! Une méthode commence par « method ». Solution : écris « method rien(...) { ... } ».
const TAILLE = 3; //! Une constante commence par « let ». Solution : écris « let TAILLE = ...; ».
int LARGEUR = 4; //! Une constante commence par « let ». Solution : écris « let LARGEUR = ...; ».
using autre; //! Pour se servir d'un autre fichier, on l'importe. Solution : écris « import nom; », sans « .gp ».
struct P { x: int, y: int } //! Chaque champ se termine par « ; ». Solution : remplace cette virgule par « ; ».
struct Q { int x; } //! Le nom d'un champ vient avant son type. Solution : écris « x: int; ».
class A { int n = 3; String nom; } //! Un champ commence par « var », ou par « let » s'il ne change pas. Solution : écris « var n: int = ...; ». | Un champ commence par « var », ou par « let » s'il ne change pas. Solution : écris « var nom: String; ».
enum F { Rond(double), Carre(int cote) } //! Il manque le nom de cette donnée. Solution : écris par exemple « Rond(valeur: double) ». | Le nom d'une donnée vient avant son type. Solution : écris « cote: int ».
method f(x: int): int { return x; } //! Le type de ce que donne une méthode s'écrit juste après « method ». Solution : écris « method(int) f(...) ».
method g(x: int) -> int { return x; } //! Le type de ce que donne une méthode s'écrit juste après « method ». Solution : écris « method(int) g(...) ».
method h(x: int = 3) { println(x); } //! Un paramètre n'a pas de valeur choisie d'avance. Solution : écris une seconde méthode du même nom, sans « x », qui appelle celle-ci.
method(int) i(x: int) => x * 2; //! Une méthode a toujours des accolades. Solution : écris « { return ...; } ».
let d: [string: int] = []; //! Un dictionnaire s'écrit avec le type de ses valeurs devant, et celui de ses clés entre crochets. Solution : écris « int[string] ».
let e: [int] = []; //! Dans un type, les crochets viennent après. Solution : écris « int[] ».
println("Bonjour"); //! Cette ligne est en dehors de toute méthode : rien ne la lancerait. Solution : écris-la dans « method main() { ... } ».
