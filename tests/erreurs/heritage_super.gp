class A { method f() { } method(int) g(x: int) { return x; } let n: int = 1; }
class C extends A {
    method h(c: C) {
        super; //! « super » s'écrit super(...), dans un constructeur, ou super.nom(...)
        super(); //! « super(...) » appelle le constructeur de la classe parente, et ne s'écrit que dans un constructeur ; pour appeler sa version d'une méthode : super.nom(...)
        super.f; //! « super » ne sert qu'à appeler : super.f(...)
        super.f<int>(); //! « f » n'attend aucun type entre « < » et « > »
        super?.f(); //! « super » s'écrit super(...), dans un constructeur, ou super.nom(...)
        super!.f(); //! « super » s'écrit super(...), dans un constructeur, ou super.nom(...)
        super[1]; //! « super » s'écrit super(...), dans un constructeur, ou super.nom(...)
        let s = super; //! « super » s'écrit super(...), dans un constructeur, ou super.nom(...)
        println(super == this); //! « super » s'écrit super(...), dans un constructeur, ou super.nom(...)
        super.n = 3; //! « super » ne sert qu'à appeler ; ce champ est aussi celui de cet objet : this.n
        super.g("a"); //! argument « x » de « g » : « int » attendu, « string » reçu
        super.g(); //! « g(int) » attend 1 argument, 0 reçu
        let k = [super]; //! « super » s'écrit super(...), dans un constructeur, ou super.nom(...)
        let l = super.g; //! « super » ne sert qu'à appeler : super.g(...)
        println(-super); //! « super » s'écrit super(...), dans un constructeur, ou super.nom(...)
    }
    static method i() { super.f(); } //! une méthode « static » n'a pas de « super » : elle appartient au type, pas à un objet
}
method main() { super.f(); } //! « super » n'existe que dans les méthodes d'une classe
