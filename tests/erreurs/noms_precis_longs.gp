// Deux imports qui finissent par le même mot : le message donne le chemin entier.
import noms_precis.cartes;
import noms_precis.outils.cartes;

method main() {
    let a = Point { z: 1 }; //! « Point » est déclaré dans noms_precis/cartes.gp et dans noms_precis/outils/cartes.gp : je ne sais pas lequel choisir. Solution : écris « noms_precis.cartes.Point » ou « noms_precis.outils.cartes.Point ».
    let b = cartes.Point { z: 1 }; //! « cartes.Point » est déclaré dans noms_precis/cartes.gp et dans noms_precis/outils/cartes.gp : je ne sais pas lequel choisir. Solution : écris « noms_precis.cartes.Point » ou « noms_precis.outils.cartes.Point ».
    let c = noms_precis.outils.cartes.Point { z: 1 };
    println(trace(1)); //! « trace(int) » est déclaré dans noms_precis/cartes.gp et dans noms_precis/outils/cartes.gp : je ne sais pas lequel choisir. Solution : écris « noms_precis.cartes.trace » ou « noms_precis.outils.cartes.trace ».
    println(cartes.TAILLE);
}
