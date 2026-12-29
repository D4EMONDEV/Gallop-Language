// Ce qu'une méthode ajoutée à un type voit de lui, et qui la voit.
import methodes_ajoutees.dates;
import methodes_ajoutees.textes;

method(string) DateTime.jourEtMois() { return "a"; }
method(string) Compte.essai() {
    nom = "${NOM} ${TAUX}"; //! « TAUX » est « private » : seules les méthodes de « Compte » peuvent s'en servir.
    println(solde); //! « solde » est « private » : seules les méthodes de « Compte » peuvent s'en servir.
    println(this.solde); //! « solde » est « private » : seules les méthodes de « Compte » peuvent s'en servir.
    println("${moitie()} ${calcule()}"); //! « moitie » est « private » : seules les méthodes de « Compte » peuvent s'en servir. | « calcule » est « private » : seules les méthodes de « Compte » peuvent s'en servir.
    println(triple()); //! « triple » est « protected » : seules « Compte » et les classes qui en héritent peuvent s'en servir.
    println(inconnue()); //! Je ne connais pas la méthode « inconnue ».
    println(Compte.TAUX); //! « TAUX » est « private » : seules les méthodes de « Compte » peuvent s'en servir.
    return super.essai(); //! « super » ne s'écrit que dans la classe elle-même. Solution : une méthode que tu lui ajoutes appelle « essai(...) ».
}

method main() {
    println(now().jourEtMois()); //! methodes_ajoutees.gp et methodes_ajoutees/dates.gp ajoutent tous les deux « DateTime.jourEtMois() ». Solution : renomme la tienne.
    println(now().cachee()); //! « DateTime » n'a pas de méthode « cachee ». Pourquoi : « methodes_ajoutees/dates.gp » l'ajoute à « DateTime », mais elle y est « private ».
    println("a".crie()); //! methodes_ajoutees/dates.gp et methodes_ajoutees/textes.gp ajoutent tous les deux « string.crie() ». Solution : renomme l'une des deux, ou rends-la « private ».
    println("a".essai()); //! « string » n'a pas de méthode « essai ».
    now().jourEtMois; //! Cette ligne ne fait rien. Solution : « jourEtMois » est une méthode ; pour l'appeler, écris « jourEtMois() ».
    let f = "a".jourEtMois; //! « string » n'a pas de champ « jourEtMois ».
    let n: string? = readLine();
    println(n.crie()); //! « n », de type « string? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    println(jourEtMois()); //! Je ne connais pas la méthode « jourEtMois ». Pourquoi : elle s'ajoute à « DateTime ». Solution : écris « valeur.jourEtMois(...) ».
    println(DateTime.jourEtMois()); //! « jourEtMois » n'est pas « static » : elle s'appelle sur un « DateTime ». Solution : écris « objet.jourEtMois ».
    let a = "a".essai; //! « string » n'a pas de champ « essai ».
}
