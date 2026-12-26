// Ce qu'une méthode ajoutée à un type voit de lui, et qui la voit.
import methodes_ajoutees.dates;
import methodes_ajoutees.textes;

method(string) DateTime.jourEtMois() { return "a"; }
method(string) Compte.essai() {
    nom = "${NOM} ${TAUX}"; //! « TAUX » est « private » : seules les méthodes de « Compte » peuvent s'en servir
    println(solde); //! « solde » est « private » : seules les méthodes de « Compte » peuvent s'en servir
    println(this.solde); //! « solde » est « private » : seules les méthodes de « Compte » peuvent s'en servir
    println("${moitie()} ${calcule()}"); //! « moitie » est « private » : seules les méthodes de « Compte » peuvent s'en servir | « calcule » est « private » : seules les méthodes de « Compte » peuvent s'en servir
    println(triple()); //! « triple » est « protected » : seules « Compte » et les classes qui en héritent peuvent s'en servir
    println(inconnue()); //! méthode inconnue « inconnue »
    println(Compte.TAUX); //! « TAUX » est « private » : seules les méthodes de « Compte » peuvent s'en servir
    return super.essai(); //! « super » ne s'écrit que dans la classe elle-même ; une méthode qu'on lui ajoute appelle essai(...)
}

method main() {
    println(now().jourEtMois()); //! « DateTime.jourEtMois() » est ajoutée par methodes_ajoutees.gp et par methodes_ajoutees/dates.gp ; renommez la vôtre
    println(now().cachee()); //! « DateTime » n'a pas de méthode « cachee » ; « methodes_ajoutees/dates.gp » l'ajoute à « DateTime », mais elle y est « private »
    println("a".crie()); //! « string.crie() » est ajoutée par methodes_ajoutees/dates.gp et par methodes_ajoutees/textes.gp ; renommez l'une des deux, ou rendez-la « private »
    println("a".essai()); //! « string » n'a pas de méthode « essai »
    now().jourEtMois; //! cette expression n'a aucun effet ; « jourEtMois » est une méthode : pour l'appeler, écrivez jourEtMois()
    let f = "a".jourEtMois; //! « string » n'a pas de champ « jourEtMois »
    let n: string? = readLine();
    println(n.crie()); //! cette valeur de type « string? » peut être null ; testez-la avec « != null », ou utilisez « ?. », « ?? » ou « ! »
    println(jourEtMois()); //! méthode inconnue « jourEtMois » ; elle s'ajoute à « DateTime » : écrivez valeur.jourEtMois(...)
    println(DateTime.jourEtMois()); //! « jourEtMois » n'est pas « static » : elle s'appelle sur un « DateTime » ; écrivez objet.jourEtMois
    let a = "a".essai; //! « string » n'a pas de champ « essai »
}
