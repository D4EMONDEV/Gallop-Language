class Compte {
    let nom: string = "a";
    private var solde: int = 0;
    private var suivi: (int) => void = x => {};
    private method(bool) verifie(n: int) { return n > 0; }
    private method(bool) verifie(s: string) { return s != ""; }
    method(int) f(n: int) { return n; }
    private method(int) f(s: string) { return s.length; }
}

class Autre {
    let compte: Compte = Compte { };
    let lu: int = Compte { }.solde; //! « solde » est « private » : seules les méthodes de « Compte » peuvent s'en servir.
    method(int) solde() { return compte.solde; } //! « solde » est « private » : seules les méthodes de « Compte » peuvent s'en servir.
}

method globale(c: Compte) { c.solde = 1; } //! « solde » est « private » : seules les méthodes de « Compte » peuvent s'en servir.

method main() {
    let c = Compte { };
    c.solde += 1; //! « solde » est « private » : seules les méthodes de « Compte » peuvent s'en servir.
    c.solde++; //! « solde » est « private » : seules les méthodes de « Compte » peuvent s'en servir.
    println([c].map(x => x.solde)[0]); //! « solde » est « private » : seules les méthodes de « Compte » peuvent s'en servir.
    c.suivi(1); //! « suivi » est « private » : seules les méthodes de « Compte » peuvent s'en servir.
    let g = c.suivi; //! « suivi » est « private » : seules les méthodes de « Compte » peuvent s'en servir.
    c.verifie(1); //! « verifie » est « private » : seules les méthodes de « Compte » peuvent s'en servir.
    let v = c.verifie; //! « verifie » est « private » : seules les méthodes de « Compte » peuvent s'en servir.
    c.f("a"); //! Pour l'argument « n » de « f », j'attendais un « int », et tu donnes un « string ».
    let f: (string) => int = c.f; //! Pour la variable « f », j'attendais « (string) => int », ce qui ne convient pas à « f ».
    let d = Compte { nom: "b", solde: 3 }; //! « solde » est « private » : seules les méthodes de « Compte » peuvent s'en servir.
    let o: Compte? = c;
    println(o!.solde); //! « solde » est « private » : seules les méthodes de « Compte » peuvent s'en servir.
}
