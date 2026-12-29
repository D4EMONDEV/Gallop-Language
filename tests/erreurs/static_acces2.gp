class Joueur {
    static let MAX = 4;
    static let NOM = "a";
    static var total: int = 0;
    private static var secret: int = 0;
    private static let CACHE = 2;
    private static method cache() {}
    static method(int) compte() { return 1; }
    static var courant: Joueur? = null;
    let nom: string = "a";
    method parle() {}
}
class Bouton {
    static var action: ((int) => void)? = null;
    static var texte: string = "ok";
    static method presse() {
        action(1); //! Cette valeur, de type « ((int) => void)? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?? » ou « ! ».
        texte(); //! « texte » est un champ, pas une méthode. Solution : retire les parenthèses.
        action!(1);
    }
}
method main() {
    println(Joueur.secret); //! « secret » est « private » : seules les méthodes de « Joueur » peuvent s'en servir.
    println(Joueur.CACHE); //! « CACHE » est « private » : seules les méthodes de « Joueur » peuvent s'en servir.
    Joueur.cache(); //! « cache » est « private » : seules les méthodes de « Joueur » peuvent s'en servir.
    let c = Joueur.cache; //! « cache » est « private » : seules les méthodes de « Joueur » peuvent s'en servir.
    println(total); //! Je ne connais pas le nom « total ». Solution : écris « Joueur.total ».
    println(MAX); //! Je ne connais pas le nom « MAX ». Solution : écris « Joueur.MAX ».
    println(CACHE); //! Je ne connais pas le nom « CACHE ».
    compte(); //! Je ne connais pas la méthode « compte ». Solution : écris « Joueur.compte ».
    Joueur.total(); //! Cette valeur de type « int » n'est pas une fonction : on ne peut pas l'appeler.
    Joueur.courant.parle(); //! Cette valeur, de type « Joueur? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?. », « ?? » ou « ! ».
    if (Joueur.courant != null) { Joueur.courant.parle(); } //! Cette valeur, de type « Joueur? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?. », « ?? » ou « ! ».
    let j = Joueur { total: 3 }; //! « total » est « static » : ce champ n'est pas dans l'objet.
    let x = Joueur; //! « Joueur » est un type, pas une valeur.
    let k = Joueur.compte;
    k(3); //! Cette fonction de type « () => int » n'attend aucun argument, et tu en donnes 1.
    Joueur.total = "a"; //! Pour cette affectation, j'attendais un « int », et tu donnes un « string ».
}
