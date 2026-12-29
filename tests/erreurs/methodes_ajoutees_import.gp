// Une méthode ajoutée ne se voit que dans les fichiers qui importent le sien.
import methodes_ajoutees.textes;

method main() {
    println(now().jourEtMois()); //! « DateTime » n'a pas de méthode « jourEtMois ». Pourquoi : « methodes_ajoutees/dates.gp » l'ajoute à « DateTime ». Solution : écris « import methodes_ajoutees.dates; ».
    println(now().cachee()); //! « DateTime » n'a pas de méthode « cachee ». Pourquoi : « methodes_ajoutees/dates.gp » l'ajoute à « DateTime », mais elle y est « private ».
    let f = now().jourEtMois; //! « DateTime » n'a pas de méthode « jourEtMois ». Pourquoi : « methodes_ajoutees/dates.gp » l'ajoute à « DateTime ». Solution : écris « import methodes_ajoutees.dates; ».
    println("a".crie());
}
