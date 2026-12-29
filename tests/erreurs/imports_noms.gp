import imports_noms.un;
import imports_noms.deux;
import imports_noms.relais;

method trois() { println(quatre()); } //! Je ne connais pas la méthode « quatre ». Pourquoi : ce nom vient de imports_noms/lointain.gp. Solution : ajoute « import imports_noms.lointain; ».

class Local {}
method(int) commun(n: int) { return n; }

method types(a: Jeton) {} //! « Jeton » est déclaré dans imports_noms/un.gp et dans imports_noms/deux.gp : je ne sais pas lequel choisir. Solution : écris « un.Jeton » ou « deux.Jeton ».
method cachés(a: Secret) {} //! Je ne connais pas le type « Secret ». Pourquoi : ce nom est « private » dans imports_noms/un.gp.
method(Lointain?) loin() { return null; } //! Je ne connais pas le type « Lointain ». Pourquoi : ce nom vient de imports_noms/lointain.gp. Solution : ajoute « import imports_noms.lointain; ».

method main() {
    let a = Jeton { n: 1 }; //! « Jeton » est déclaré dans imports_noms/un.gp et dans imports_noms/deux.gp : je ne sais pas lequel choisir. Solution : écris « un.Jeton » ou « deux.Jeton ».
    let b = Couleur.Rouge; //! « Couleur » est déclaré dans imports_noms/un.gp et dans imports_noms/deux.gp : je ne sais pas lequel choisir. Solution : écris « un.Couleur » ou « deux.Couleur ».
    let c = Lointain { n: 1 }; //! Je ne connais pas le type « Lointain ». Pourquoi : ce nom vient de imports_noms/lointain.gp. Solution : ajoute « import imports_noms.lointain; ».
    let d = Etat.Pret; //! Je ne connais pas le nom « Etat ». Pourquoi : ce nom vient de imports_noms/lointain.gp. Solution : ajoute « import imports_noms.lointain; ».
    println(cache()); //! Je ne connais pas la méthode « cache ». Pourquoi : ce nom est « private » dans imports_noms/un.gp.
    let f = cache; //! Je ne connais pas le nom « cache ». Pourquoi : ce nom est « private » dans imports_noms/un.gp.
    let k: int = local(); //! Pour la variable « k », j'attendais un « int », et tu donnes un « string ».
    inconnu(); //! Je ne connais pas la méthode « inconnu ».
    println(jetonUn().n + relais().n);
}
