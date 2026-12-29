interface A {
    method(string) nom();
    method(int) sansFin() { println("x"); } //! « sansFin » peut se terminer sans renvoyer de « int ». Solution : ajoute un « return » sur ce chemin.
    method corps() {
        println(x); //! Je ne connais pas le nom « x ».
        this.nom = "a"; //! On ne peut pas donner une valeur à ceci.
        println(this.taille); //! « A » n'a pas de champ « taille ». Pourquoi : une interface ne donne accès qu'à ses méthodes.
        this = this; //! « this » ne se remplace pas.
        nom() = "b"; //! Tu changes ici une copie, qui disparaît aussitôt. Solution : range d'abord le résultat dans une « var ».
        let c: C = this; //! Pour la variable « c », j'attendais un « C », et tu donnes un « A ». Solution : retrouve la classe de l'objet avec « is », « if (x is C(c)) { ... } ».
        joue(); //! Je ne connais pas la méthode « joue ». Solution : pour appeler celle de « C », retrouve d'abord cette classe, « if (x is C(c)) { ... } ».
        this.joue(); //! « A » n'a pas de méthode « joue ». Solution : pour appeler celle de « C », retrouve d'abord cette classe, « if (x is C(c)) { ... } ».
        vole(); //! Je ne connais pas la méthode « vole ».
        println(this); //! Je ne sais pas afficher un « A ». Solution : ajoute « method(string) toString() » à « A ».
        let f = () => this.nom() + 1; //! « + » ne s'applique pas à un « string » et un « int ». Solution : mets la valeur dans le texte, « "${...}" ».
        let n: int = nom(); //! Pour la variable « n », j'attendais un « int », et tu donnes un « string ».
        match (this) { C(c) => c.joue(); } //! Un « match » sur un « A » doit se terminer par « else ».
    }
}
class C implements A {
    let n: int;
    constructor() { corps(); n = 1; } //! L'objet n'est pas encore complet. Solution : donne d'abord une valeur à : n.
    method(string) nom() { return ""; }
    method joue() { this.corps(1); } //! « corps() » n'attend aucun argument, et tu en donnes 1.
}
method main() {}
