// Un type ou une constante du même nom qu'un import passe devant lui.
import noms_precis.cartes;
import noms_precis.outils.dessin;

enum cartes { TAILLE, Point }
let dessin = "abc";

method main() {
    println(cartes.TAILLE);
    println(cartes.Point == cartes.TAILLE);
    println(dessin.length);
    println(noms_precis.cartes.TAILLE + noms_precis.outils.dessin.TAILLE);
}
