class Joueur {
    let nom: string = "a";
    let action: (int) => int = x => x;
    var score: int = 0;
    static var total: int = 0;
    method parle() {}
    static method test(total: int) {
        println(nom); //! « nom » est le champ d'un objet, et une méthode « static » n'en a pas. Solution : écris « objet.nom », ou retire « static ».
        parle(); //! « parle » est la méthode d'un objet, et une méthode « static » n'en a pas. Solution : écris « objet.parle », ou retire « static ».
        println(this.nom); //! Une méthode « static » n'a pas de « this ». Pourquoi : elle appartient au type, pas à un objet.
        let f = parle; //! « parle » est la méthode d'un objet, et une méthode « static » n'en a pas. Solution : écris « objet.parle », ou retire « static ».
        let g = () => nom; //! « nom » est le champ d'un objet, et une méthode « static » n'en a pas. Solution : écris « objet.nom », ou retire « static ».
        score = 2; //! « score » est le champ d'un objet, et une méthode « static » n'en a pas. Solution : écris « objet.score », ou retire « static ».
        action(3); //! « action » est le champ d'un objet, et une méthode « static » n'en a pas. Solution : écris « objet.action », ou retire « static ».
        let h = () => this; //! Une méthode « static » n'a pas de « this ». Pourquoi : elle appartient au type, pas à un objet.
        total = 3; //! « total » désigne ici le paramètre. Solution : pour changer le champ, écris « Joueur.total ».
        Joueur.total = total;
    }
}
struct Point {
    x: int;
    method avance() { x++; }
    static method test() { x = 1; } //! « x » est le champ d'un objet, et une méthode « static » n'en a pas. Solution : écris « objet.x », ou retire « static ».
}
method main() {
    let j = Joueur { };
    println(j.total); //! « total » est « static » : il appartient au type, pas à un objet. Solution : écris « Joueur.total ».
    j.test(1); //! « test » est « static » : il appartient au type, pas à un objet. Solution : écris « Joueur.test ».
    j.total = 3; //! « total » est « static » : il appartient au type, pas à un objet. Solution : écris « Joueur.total ».
    let f = j.test; //! « test » est « static » : il appartient au type, pas à un objet. Solution : écris « Joueur.test ».
}
