interface I {
    static let a = 1; //! Une interface n'a rien de « static ». Solution : écris-le dans une classe, une struct ou un enum.
    static method b() {} //! Une interface n'a rien de « static ». Solution : écris-le dans une classe, une struct ou un enum.
    private static method c() {} //! Une interface n'a rien de « static ». Solution : écris-le dans une classe, une struct ou un enum.
    method d();
}
struct S {
    static x: int; //! Il manque « let », « var » ou « method » après « static ».
    static constructor() {} //! Une struct n'a pas de constructeur. Solution : pour la créer, écris « S { champ: valeur } ».
    static destructor() {} //! Une struct n'a pas de destructeur. Pourquoi : elle est copiée, et chaque copie le lancerait. Solution : utilise une classe.
}
enum E {
    A, B
    static C //! Il manque « let », « var » ou « method » après « static ».
    static let d = 1;
}
class F {
    method g() {
        if (true) {
            println("");
    static var x: int = 1; //! « static » n'a rien à faire dans une méthode. Solution : il manque sans doute « } » un peu plus haut.
    private static method h() {}
}
struct T {
    a: int[E.d * 2] = [0; 2]; //! Une taille est un nombre ou une constante, pas un calcul. Solution : donne un nom à ce calcul avec « let TAILLE = ...; ».
    b: int[E.d.x] = [0; 2]; //! Une taille est un nombre ou une constante, pas un calcul. Solution : donne un nom à ce calcul avec « let TAILLE = ...; ».
}
method main() {}
