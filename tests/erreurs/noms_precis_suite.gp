import noms_precis.cartes;
import noms_precis.dessin;

method suite() {
    println(cartes); //! nom inconnu « cartes » ; c'est un fichier importé : écrivez cartes.Nom pour ce qu'il déclare
    println(noms_precis.dessin); //! nom inconnu « noms_precis »
    noms_precis.dessin.rien(); //! méthode inconnue « noms_precis.dessin.rien » ; noms_precis/dessin.gp ne déclare rien de ce nom
    noms_precis.trace(1); //! nom inconnu « noms_precis »
    try { println(1); } catch (e: cartes.Rate) { } //! type inconnu « cartes.Rate » ; noms_precis/cartes.gp ne déclare rien de ce nom
    let c = cartes.Couleur.Rouge;
    match (c) { cartes.Couleur.Vert => { } dessin.Couleur.Rouge => { } else => { } } //! l'enum « Couleur » n'a pas de cas « cartes.Couleur.Vert » | l'enum « Couleur » n'a pas de cas « dessin.Couleur.Rouge »
    cartes.TAILLE = 3; //! « TAILLE » est une constante et n'est pas modifiable
    let n = cartes.Compteur.rien; //! « Compteur » n'a pas de membre « static » « rien »
    let q: cartes.Pile<int, int>? = null; //! « Pile<T> » attend 1 type, 2 donnés
    let r = cartes?.TAILLE; //! nom inconnu « cartes » ; c'est un fichier importé : écrivez cartes.Nom pour ce qu'il déclare
    match (cartes.Chien("a")) { cartes.Point => { } cartes.Animal => {} else => { } } //! aucune classe n'hérite de « Chien » : « match » n'a rien à distinguer
    let u: cartes = 3; //! type inconnu « cartes » ; c'est un fichier importé : écrivez cartes.Nom pour ce qu'il déclare
    let v = cartes.trace;
    v("a"); //! argument de la fonction : « int » attendu, « string » reçu
    test.x(); //! nom inconnu « test »
}

let REGLE = cartes.trace; //! « cartes.trace » est une méthode ; une constante ne contient pas de fonction
let CALCUL = cartes.trace(1); //! une constante est calculée avant de lancer le programme : elle ne peut pas appeler « trace »
let BON = cartes.TAILLE * 2;
let OBJET = cartes.Point { x: 1, y: 2 }; //! une constante ne contient ni objet ni struct, pas même « cartes.Point »

method main() { cartes(); let dessin = 3; println(dessin.TAILLE); } //! méthode inconnue « cartes » ; c'est un fichier importé : écrivez cartes.Nom pour ce qu'il déclare | « int » n'a pas de champs
