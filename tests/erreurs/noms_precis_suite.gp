import noms_precis.cartes;
import noms_precis.dessin;

method suite() {
    println(cartes); //! Je ne connais pas le nom « cartes ». Solution : c'est un fichier importé ; écris « cartes.Nom » pour ce qu'il déclare.
    println(noms_precis.dessin); //! Je ne connais pas le nom « noms_precis ».
    noms_precis.dessin.rien(); //! Je ne connais pas la méthode « noms_precis.dessin.rien ». Pourquoi : noms_precis/dessin.gp ne déclare rien de ce nom.
    noms_precis.trace(1); //! Je ne connais pas le nom « noms_precis ».
    try { println(1); } catch (e: cartes.Rate) { } //! Je ne connais pas le type « cartes.Rate ». Pourquoi : noms_precis/cartes.gp ne déclare rien de ce nom.
    let c = cartes.Couleur.Rouge;
    match (c) { cartes.Couleur.Vert => { } dessin.Couleur.Rouge => { } else => { } } //! L'enum « Couleur » n'a pas de cas « cartes.Couleur.Vert ». | L'enum « Couleur » n'a pas de cas « dessin.Couleur.Rouge ».
    cartes.TAILLE = 3; //! Tu ne peux pas changer « TAILLE » : c'est une constante.
    let n = cartes.Compteur.rien; //! « Compteur » n'a pas de membre « static » « rien ».
    let q: cartes.Pile<int, int>? = null; //! « Pile<T> » attend 1 type, et tu en donnes 2.
    let r = cartes?.TAILLE; //! Je ne connais pas le nom « cartes ». Solution : c'est un fichier importé ; écris « cartes.Nom » pour ce qu'il déclare.
    match (cartes.Chien("a")) { cartes.Point => { } cartes.Animal => {} else => { } } //! « match » n'a rien à distinguer : aucune classe n'hérite de « Chien ».
    let u: cartes = 3; //! Je ne connais pas le type « cartes ». Solution : c'est un fichier importé ; écris « cartes.Nom » pour ce qu'il déclare.
    let v = cartes.trace;
    v("a"); //! Pour l'argument de la fonction, j'attendais un « int », et tu donnes un « string ».
    test.x(); //! Je ne connais pas le nom « test ».
}

let REGLE = cartes.trace; //! « cartes.trace » est une méthode, et une constante ne contient pas de fonction.
let CALCUL = cartes.trace(1); //! Une constante ne peut pas appeler « trace ». Pourquoi : elle est calculée avant de lancer le programme.
let BON = cartes.TAILLE * 2;
let OBJET = cartes.Point { x: 1, y: 2 }; //! Une constante ne contient ni objet ni struct, pas même « cartes.Point ».

method main() { cartes(); let dessin = 3; println(dessin.TAILLE); } //! Je ne connais pas la méthode « cartes ». Solution : c'est un fichier importé ; écris « cartes.Nom » pour ce qu'il déclare. | « int » n'a pas de champs.
