interface Animal {
    method cri();
    method(string) nom() { return "x"; }
    method dort() {}
    method mange() {}
}
class Chien implements Animal {
    static method cri() {} //! « Animal » demande cette méthode à chaque objet : elle ne peut pas être « static ».
    static method(string) nom() { return "y"; } //! « Animal » demande cette méthode à chaque objet : elle ne peut pas être « static ».
    static var dort: int = 0; //! « Animal » donne déjà une méthode « dort » à « Chien ». Solution : donne un autre nom à ce membre « static ».
    static method mange(quoi: string) {} //! « Animal » donne déjà une méthode « mange » à « Chien ». Solution : donne un autre nom à ce membre « static ».
}
class Joueur {
    static let MAX = 4;
    static var total: int = 0;
    static method compte() {}
    static method(int) compte(x: int) { return x; }
    static method(string) compte(y: int) { return ""; } //! « compte(int) » existe déjà avec ces paramètres. Pourquoi : le type de retour ne suffit pas à distinguer deux méthodes.
    static var total: int = 1; //! « Joueur » a déjà un champ « total ».
    static let score = 1; //! « Joueur » a déjà un champ « score ».
    static method MAX() {} //! « Joueur » a déjà un champ « MAX ».
    static method score() {} //! « Joueur » a déjà un champ « score ».
    method total() {} //! « Joueur » a déjà un champ « total ».
    method compte(s: string) {} //! « compte » existe avec et sans « static ». Solution : donne un autre nom à l'une des deux.
    static method println() {} //! « println » est déjà une méthode de Gallop. Solution : choisis un autre nom.
    static method Chien() {} //! « Chien » est déjà le nom d'un type.
    let score: int = 0;
}
enum Sens {
    Nord, Sud(x: int)
    static let Nord = 1; //! « Sens » a déjà un cas « Nord ».
    static var Sud: int = 1; //! « Sens » a déjà un cas « Sud ».
    static method Nord() {} //! « Sens » a déjà un champ « Nord ».
    static let EST = Sens.Est; //! L'enum « Sens » n'a pas de cas « Est ».
}
method main() {}
