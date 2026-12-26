class Joueur {
    let nom: string = "a";
    let action: (int) => int = x => x;
    var score: int = 0;
    static var total: int = 0;
    method parle() {}
    static method test(total: int) {
        println(nom); //! « nom » est le champ d'un objet, et une méthode « static » n'en a pas ; écrivez objet.nom, ou retirez « static »
        parle(); //! « parle » est la méthode d'un objet, et une méthode « static » n'en a pas ; écrivez objet.parle
        println(this.nom); //! une méthode « static » n'a pas de « this » : elle appartient au type, pas à un objet
        let f = parle; //! « parle » est la méthode d'un objet
        let g = () => nom; //! « nom » est le champ d'un objet
        score = 2; //! « score » est le champ d'un objet
        action(3); //! « action » est le champ d'un objet
        let h = () => this; //! une méthode « static » n'a pas de « this »
        total = 3; //! « total » désigne ici le paramètre ; pour modifier le champ, écrivez Joueur.total
        Joueur.total = total;
    }
}
struct Point {
    x: int;
    method avance() { x++; }
    static method test() { x = 1; } //! « x » est le champ d'un objet
}
method main() {
    let j = Joueur { };
    println(j.total); //! « total » est « static » : ce membre appartient au type ; écrivez Joueur.total
    j.test(1); //! « test » est « static » : ce membre appartient au type ; écrivez Joueur.test
    j.total = 3; //! « total » est « static »
    let f = j.test; //! « test » est « static »
}
