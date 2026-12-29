class C {
    static private var a = 1; //! Ces mots ne sont pas dans le bon ordre. Solution : écris « private » avant « static ». | Il manque le type de ce champ « var ». Solution : écris « static var a: type = ...; ».
    let t: int[C.2]; //! Une taille est un nombre ou une constante, pas un calcul. Solution : donne un nom à ce calcul avec « let TAILLE = ...; ».
}
interface I {
    static constructor() {} //! Une interface n'a rien de « static ». Solution : écris-le dans une classe, une struct ou un enum.
}
struct S { static destructor() {} x: int; } //! Une struct n'a pas de destructeur. Pourquoi : elle est copiée, et chaque copie le lancerait. Solution : utilise une classe.
method main() {}
