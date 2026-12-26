import noms_precis.cartes;
import noms_precis.dessin;

class Point { let z: int; }
private method(int) trace(x: int) { return x; }

method f(p: Point, q: cartes.Truc, r: dessin.Point, s: autre.Point, t: cartes.secrete) { } //! « Point » est déclaré dans noms_precis.gp et dans noms_precis/cartes.gp ; renommez le vôtre, ou précisez pour l'autre : cartes.Point | type inconnu « cartes.Truc » ; noms_precis/cartes.gp ne déclare rien de ce nom | type inconnu « autre.Point » ; « autre » n'est pas un fichier importé ici | type inconnu « cartes.secrete » ; ce nom est « private » dans noms_precis/cartes.gp

method main() {
    let p = Point { z: 1 }; //! « Point » est déclaré dans noms_precis.gp et dans noms_precis/cartes.gp ; renommez le vôtre, ou précisez pour l'autre : cartes.Point
    let q = cartes.Truc { x: 1 }; //! type inconnu « cartes.Truc » ; noms_precis/cartes.gp ne déclare rien de ce nom
    let c = Couleur.Rouge; //! « Couleur » est déclaré dans noms_precis/cartes.gp et dans noms_precis/dessin.gp ; précisez : cartes.Couleur ou dessin.Couleur
    let d = cartes.Couleur.Vert; //! l'enum « Couleur » n'a pas de cas « Vert »
    cartes.secrete(); //! méthode inconnue « cartes.secrete » ; ce nom est « private » dans noms_precis/cartes.gp
    cartes.inconnue(1); //! méthode inconnue « cartes.inconnue » ; noms_precis/cartes.gp ne déclare rien de ce nom
    println(cartes.inconnue); //! nom inconnu « cartes.inconnue » ; noms_precis/cartes.gp ne déclare rien de ce nom
    println(cartes); //! nom inconnu « cartes » ; c'est un fichier importé : écrivez cartes.Nom pour ce qu'il déclare
    println(trace(1)); //! « trace(int) » est déclaré dans noms_precis.gp et dans noms_precis/cartes.gp ; renommez le vôtre, ou précisez pour l'autre : cartes.trace
    let e = cartes.Couleur; //! « cartes.Couleur » est un enum ; écrivez cartes.Couleur.Cas
    let g = cartes.Point(1, 2); //! « cartes.Point » est un type ; une valeur se crée avec cartes.Point { champ: valeur }
    let h = cartes.Animal { nom: "a" }; //! « cartes.Animal » a un constructeur ; créez l'objet avec cartes.Animal(...)
    let i = cartes.TAILLE(3); //! « cartes.TAILLE » est une constante, pas une méthode
    let j: int[cartes.RIEN] = [1]; //! nom inconnu « cartes.RIEN » ; noms_precis/cartes.gp ne déclare rien de ce nom
    let k = cartes.trace<int>(1); //! « trace » n'attend aucun type entre « < » et « > »
}
