interface A {
    method(string) nom();
    method(int) sansFin() { println("x"); } //! « sansFin » peut se terminer sans renvoyer de valeur de type « int »
    method corps() {
        println(x); //! nom inconnu « x »
        this.nom = "a"; //! on ne peut pas affecter une valeur à cette expression
        println(this.taille); //! « A » n'a pas de champ « taille » : une interface ne donne accès qu'à ses méthodes
        this = this; //! « this » ne se remplace pas
        nom() = "b"; //! affectation dans une copie temporaire
        let c: C = this; //! « C » attendu, « A » reçu ; « is » permet de retrouver la classe d'un objet : if (x is C(c)) { ... }
        joue(); //! méthode inconnue « joue » ; pour appeler celle de « C », retrouvez d'abord cette classe
        this.joue(); //! « A » n'a pas de méthode « joue » ; pour appeler celle de « C »
        vole(); //! méthode inconnue « vole »
        println(this); //! une valeur de type « A » ne peut pas être affichée
        let f = () => this.nom() + 1; //! « + » ne s'applique pas à « string » et « int »
        let n: int = nom(); //! « int » attendu, « string » reçu
        match (this) { C(c) => c.joue(); } //! doit se terminer par « else »
    }
}
class C implements A {
    let n: int;
    constructor() { corps(); n = 1; } //! l'objet n'est pas encore complet ; donnez d'abord une valeur à : n
    method(string) nom() { return ""; }
    method joue() { this.corps(1); } //! « corps() » attend 0 argument, 1 reçu
}
method main() {}
