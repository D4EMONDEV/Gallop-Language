class C {
    static private var a = 1; //! « private » se place avant « static » | le type d'un champ « var » s'écrit toujours
    let t: int[C.2]; //! une taille est un nombre ou une constante
}
interface I {
    static constructor() {} //! une interface n'a pas de membre « static »
}
struct S { static destructor() {} x: int; } //! une struct n'a pas de destructeur
method main() {}
