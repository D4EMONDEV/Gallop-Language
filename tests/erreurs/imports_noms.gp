import imports_noms.un;
import imports_noms.deux;
import imports_noms.relais;

method trois() { println(quatre()); } //! méthode inconnue « quatre » ; ce nom vient de imports_noms/lointain.gp : ajoutez « import imports_noms.lointain; »

class Local {}
method(int) commun(n: int) { return n; }

method types(a: Jeton) {} //! « Jeton » est déclaré dans imports_noms/un.gp et dans imports_noms/deux.gp
method cachés(a: Secret) {} //! type inconnu « Secret » ; ce nom est « private » dans imports_noms/un.gp
method(Lointain?) loin() { return null; } //! type inconnu « Lointain » ; ce nom vient de imports_noms/lointain.gp : ajoutez « import imports_noms.lointain; »

method main() {
    let a = Jeton { n: 1 }; //! « Jeton » est déclaré dans
    let b = Couleur.Rouge; //! « Couleur » est déclaré dans
    let c = Lointain { n: 1 }; //! type inconnu « Lointain » ; ce nom vient de
    let d = Etat.Pret; //! nom inconnu « Etat » ; ce nom vient de imports_noms/lointain.gp
    println(cache()); //! méthode inconnue « cache » ; ce nom est « private » dans imports_noms/un.gp
    let f = cache; //! nom inconnu « cache » ; ce nom est « private » dans
    let k: int = local(); //! « int » attendu, « string » reçu
    inconnu(); //! méthode inconnue « inconnu »
    println(jetonUn().n + relais().n);
}
