import noms_precis.cartes;
import noms_precis.dessin;

class Point { let z: int; }
private method(int) trace(x: int) { return x; }

method f(p: Point, q: cartes.Truc, r: dessin.Point, s: autre.Point, t: cartes.secrete) { } //! « Point » est déclaré dans noms_precis.gp et dans noms_precis/cartes.gp : je ne sais pas lequel choisir. Solution : renomme le tien, ou écris « cartes.Point » pour l'autre. | Je ne connais pas le type « cartes.Truc ». Pourquoi : noms_precis/cartes.gp ne déclare rien de ce nom. | Je ne connais pas le type « autre.Point ». Pourquoi : « autre » n'est pas un fichier importé ici. | Je ne connais pas le type « cartes.secrete ». Pourquoi : ce nom est « private » dans noms_precis/cartes.gp.

method main() {
    let p = Point { z: 1 }; //! « Point » est déclaré dans noms_precis.gp et dans noms_precis/cartes.gp : je ne sais pas lequel choisir. Solution : renomme le tien, ou écris « cartes.Point » pour l'autre.
    let q = cartes.Truc { x: 1 }; //! Je ne connais pas le type « cartes.Truc ». Pourquoi : noms_precis/cartes.gp ne déclare rien de ce nom.
    let c = Couleur.Rouge; //! « Couleur » est déclaré dans noms_precis/cartes.gp et dans noms_precis/dessin.gp : je ne sais pas lequel choisir. Solution : écris « cartes.Couleur » ou « dessin.Couleur ».
    let d = cartes.Couleur.Vert; //! L'enum « Couleur » n'a pas de cas « Vert ».
    cartes.secrete(); //! Je ne connais pas la méthode « cartes.secrete ». Pourquoi : ce nom est « private » dans noms_precis/cartes.gp.
    cartes.inconnue(1); //! Je ne connais pas la méthode « cartes.inconnue ». Pourquoi : noms_precis/cartes.gp ne déclare rien de ce nom.
    println(cartes.inconnue); //! Je ne connais pas le nom « cartes.inconnue ». Pourquoi : noms_precis/cartes.gp ne déclare rien de ce nom.
    println(cartes); //! Je ne connais pas le nom « cartes ». Solution : c'est un fichier importé ; écris « cartes.Nom » pour ce qu'il déclare.
    println(trace(1)); //! « trace(int) » est déclaré dans noms_precis.gp et dans noms_precis/cartes.gp : je ne sais pas lequel choisir. Solution : renomme le tien, ou écris « cartes.trace » pour l'autre.
    let e = cartes.Couleur; //! « cartes.Couleur » est un enum, pas une valeur. Solution : écris « cartes.Couleur.Cas ».
    let g = cartes.Point(1, 2); //! « cartes.Point » n'a pas de constructeur. Solution : écris « cartes.Point { x: ..., y: ... } ».
    let h = cartes.Animal { nom: "a" }; //! « cartes.Animal » a un constructeur. Solution : crée l'objet avec « cartes.Animal(...) ».
    let i = cartes.TAILLE(3); //! « cartes.TAILLE » est une constante, pas une méthode.
    let j: int[cartes.RIEN] = [1]; //! Je ne connais pas le nom « cartes.RIEN ». Pourquoi : noms_precis/cartes.gp ne déclare rien de ce nom.
    let k = cartes.trace<int>(1); //! « trace » n'attend aucun type entre « < » et « > ».
}
