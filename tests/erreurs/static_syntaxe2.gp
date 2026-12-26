interface I {
    static let a = 1; //! une interface n'a pas de membre « static » ; écrivez-le dans une classe, une struct ou un enum
    static method b() {} //! une interface n'a pas de membre « static »
    private static method c() {} //! une interface n'a pas de membre « static »
    method d();
}
struct S {
    static x: int; //! « let », « var » ou « method » attendu après « static »
    static constructor() {} //! une struct n'a pas de constructeur ; elle se crée avec S { champ: valeur }
    static destructor() {} //! une struct n'a pas de destructeur
}
enum E {
    A, B
    static C //! « let », « var » ou « method » attendu après « static »
    static let d = 1;
}
class F {
    method g() {
        if (true) {
            println("");
    static var x: int = 1; //! « static » dans le corps d'une méthode ; il manque sans doute « } » avant
    private static method h() {}
}
struct T {
    a: int[E.d * 2] = [0; 2]; //! une taille est un nombre ou une constante ; donnez un nom à ce calcul
    b: int[E.d.x] = [0; 2]; //! une taille est un nombre ou une constante ; donnez un nom à ce calcul
}
method main() {}
