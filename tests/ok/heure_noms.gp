// Le nom DateTime reste libre pour une constante ou une méthode, même d'un fichier importé.
import heure_noms.constante;
import heure_noms.methode;
import heure_noms.date;

method main() {
    println(depuisConstante());
    println(depuisMethode());
    println(DateTime());            // celle de « methode » : ici, ce nom ne désigne donc pas le type
    println(annee(noel()));
    println(now().year > 2000);
}
