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
    let lu: int = Compte { }.solde; //! « solde » est « private » : seules les méthodes de « Compte » peuvent s'en servir
    method(int) solde() { return compte.solde; } //! « solde » est « private » : seules les méthodes de « Compte »
}

method globale(c: Compte) { c.solde = 1; } //! « solde » est « private »

method main() {
    let c = Compte { };
    c.solde += 1; //! « solde » est « private »
    c.solde++; //! « solde » est « private »
    println([c].map(x => x.solde)[0]); //! « solde » est « private »
    c.suivi(1); //! « suivi » est « private »
    let g = c.suivi; //! « suivi » est « private »
    c.verifie(1); //! « verifie » est « private »
    let v = c.verifie; //! « verifie » est « private »
    c.f("a"); //! argument « n » de « f » : « int » attendu, « string » reçu
    let f: (string) => int = c.f; //! « (string) => int » attendu, ce qui ne convient pas à « f »
    let d = Compte { nom: "b", solde: 3 }; //! « solde » est « private »
    let o: Compte? = c;
    println(o!.solde); //! « solde » est « private »
}
