static let A = 1; //! « static » ne sert que dans un type. Pourquoi : ici, rien n'appartient à un objet. Solution : retire-le.
static method f() {} //! « static » ne sert que dans un type. Pourquoi : ici, rien n'appartient à un objet. Solution : retire-le.
private static class B {} //! « static » ne sert que dans un type. Pourquoi : ici, rien n'appartient à un objet. Solution : retire-le.
class C {
    static total: int = 0; //! Il manque « let », « var » ou « method » après « static ».
    static var a; //! Un champ « static » reçoit sa valeur tout de suite. Solution : écris « static var a: type = ...; ».
    static var b = 3; //! Il manque le type de ce champ « var ». Solution : écris « static var b: type = ...; ».
    static let c; //! Un champ « static » reçoit sa valeur tout de suite. Solution : écris « static let c = ...; ».
    static var d: int; //! Un champ « static » reçoit sa valeur tout de suite. Solution : écris « static var d: type = ...; ».
    static var e: int?;
    static let f: int?; //! Un champ « static » reçoit sa valeur tout de suite. Solution : écris « static let f = ...; ».
    static private let g = 1; //! Ces mots ne sont pas dans le bon ordre. Solution : écris « private » avant « static ».
    static override method h() {} //! Une méthode « static » ne remplace pas celle d'un autre type. Pourquoi : elle n'appartient à aucun objet. Solution : retire « static » ou « override ».
    private override static method i() {} //! Une méthode « static » ne remplace pas celle d'un autre type. Pourquoi : elle n'appartient à aucun objet. Solution : retire « static » ou « override ».
    static constructor() {} //! « static » est de trop. Pourquoi : un constructeur s'occupe toujours d'un objet.
    static destructor() {} //! « static » est de trop. Pourquoi : un destructeur s'occupe toujours d'un objet.
    static weak j: C? = null; //! Il manque « var » après « weak ».
    static static let k = 1; //! Il manque « let », « var » ou « method » après « static ».
    static extends l; //! Il manque « let », « var » ou « method » après « static ».
}
method main() {}
