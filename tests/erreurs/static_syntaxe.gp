static let A = 1; //! « static » ne sert que dans un type ; ici, rien n'appartient à un objet
static method f() {} //! « static » ne sert que dans un type ; ici, rien n'appartient à un objet
private static class B {} //! « static » ne sert que dans un type ; ici, rien n'appartient à un objet
class C {
    static total: int = 0; //! « let », « var » ou « method » attendu après « static »
    static var a; //! un champ « static » reçoit sa valeur ici : static var a: type = ...;
    static var b = 3; //! le type d'un champ « var » s'écrit toujours : static var b: type = ...;
    static let c; //! un champ « static » reçoit sa valeur ici : static let c = ...;
    static var d: int; //! un champ « static » reçoit sa valeur ici : static var d: type = ...;
    static var e: int?;
    static let f: int?; //! un champ « static » reçoit sa valeur ici : static let f = ...;
    static private let g = 1; //! « private » se place avant « static »
    static override method h() {} //! une méthode « static » n'appartient à aucun objet : elle ne remplace pas celle d'un autre type
    private override static method i() {} //! une méthode « static » n'appartient à aucun objet : elle ne remplace pas celle d'un autre type
    static constructor() {} //! « static » est de trop : un constructeur s'occupe toujours d'un objet
    static destructor() {} //! « static » est de trop : un destructeur s'occupe toujours d'un objet
    static weak j: C? = null; //! « var » attendu après « weak »
    static static let k = 1; //! « let », « var » ou « method » attendu après « static »
    static extends l; //! « let », « var » ou « method » attendu après « static »
}
method main() {}
