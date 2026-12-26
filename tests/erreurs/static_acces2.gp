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
        action(1); //! peut être null
        texte(); //! « texte » est un champ, pas une méthode
        action!(1);
    }
}
method main() {
    println(Joueur.secret); //! « secret » est « private » : seules les méthodes de « Joueur » peuvent s'en servir
    println(Joueur.CACHE); //! « CACHE » est « private »
    Joueur.cache(); //! « cache » est « private »
    let c = Joueur.cache; //! « cache » est « private »
    println(total); //! nom inconnu « total » ; écrivez Joueur.total
    println(MAX); //! nom inconnu « MAX » ; écrivez Joueur.MAX
    println(CACHE); //! nom inconnu « CACHE »
    compte(); //! méthode inconnue « compte » ; écrivez Joueur.compte
    Joueur.total(); //! une valeur de type « int » n'est pas une fonction et ne peut pas être appelée
    Joueur.courant.parle(); //! cette valeur de type « Joueur? » peut être null ; testez-la en la nommant
    if (Joueur.courant != null) { Joueur.courant.parle(); } //! cette valeur de type « Joueur? » peut être null
    let j = Joueur { total: 3 }; //! « total » est « static » : ce champ n'est pas dans l'objet
    let x = Joueur; //! « Joueur » est un type, pas une valeur
    let k = Joueur.compte;
    k(3); //! cette fonction de type « () => int » attend 0 argument, 1 reçu
    Joueur.total = "a"; //! affectation : « int » attendu, « string » reçu
}
