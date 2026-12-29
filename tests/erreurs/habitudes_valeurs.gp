// De même pour les comparaisons et les objets.
struct P { x: int; y: int = 2; z: int?; }
class A { var n: int = 0; }
method main() {
    let s = "ab"; let n = 3;
    println(s[0] == "a"); //! « == » ne s'applique pas à un « char » et un « string ». Solution : un seul caractère s'écrit entre apostrophes, « 'a' ».
    println(s == 'a'); //! « == » ne s'applique pas à un « string » et un « char ». Solution : un texte s'écrit entre guillemets, même d'un seul caractère.
    println("a" < "b"); //! « < » ne s'applique pas à un « string » et un « string ». Solution : pour ranger des textes dans l'ordre, mets-les dans un tableau, et utilise « sort() ».
    println(1 < n < 5); //! « < » ne s'applique pas à un « bool » et un « int ». Solution : compare en deux fois, « 1 < n && n < 5 ».
    println(P(1, 2)); //! « P » n'a pas de constructeur. Solution : écris « P { x: ... } ».
    println(A()); //! « A » n'a pas de constructeur. Solution : écris « A { } ».
}
