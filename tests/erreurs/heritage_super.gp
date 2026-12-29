class A { method f() { } method(int) g(x: int) { return x; } let n: int = 1; }
class C extends A {
    method h(c: C) {
        super; //! « super » ne s'écrit pas seul. Solution : écris « super(...) » dans un constructeur, ou « super.nom(...) ».
        super(); //! « super(...) » ne s'écrit que dans un constructeur. Pourquoi : il appelle celui de la classe parente. Solution : pour appeler sa version d'une méthode, écris « super.nom(...) ».
        super.f; //! « super » ne sert qu'à appeler. Solution : écris « super.f(...) ».
        super.f<int>(); //! « f » n'attend aucun type entre « < » et « > ».
        super?.f(); //! « super » ne s'écrit pas seul. Solution : écris « super(...) » dans un constructeur, ou « super.nom(...) ».
        super!.f(); //! « super » ne s'écrit pas seul. Solution : écris « super(...) » dans un constructeur, ou « super.nom(...) ».
        super[1]; //! « super » ne s'écrit pas seul. Solution : écris « super(...) » dans un constructeur, ou « super.nom(...) ».
        let s = super; //! « super » ne s'écrit pas seul. Solution : écris « super(...) » dans un constructeur, ou « super.nom(...) ».
        println(super == this); //! « super » ne s'écrit pas seul. Solution : écris « super(...) » dans un constructeur, ou « super.nom(...) ».
        super.n = 3; //! « super » ne sert qu'à appeler. Solution : ce champ est aussi celui de cet objet, « this.n ».
        super.g("a"); //! Pour l'argument « x » de « g », j'attendais un « int », et tu donnes un « string ».
        super.g(); //! « g(int) » attend 1 argument, et tu n'en donnes pas.
        let k = [super]; //! « super » ne s'écrit pas seul. Solution : écris « super(...) » dans un constructeur, ou « super.nom(...) ».
        let l = super.g; //! « super » ne sert qu'à appeler. Solution : écris « super.g(...) ».
        println(-super); //! « super » ne s'écrit pas seul. Solution : écris « super(...) » dans un constructeur, ou « super.nom(...) ».
    }
    static method i() { super.f(); } //! Une méthode « static » n'a pas de « super ». Pourquoi : elle appartient au type, pas à un objet.
}
method main() { super.f(); } //! « super » n'existe que dans les méthodes d'une classe.
