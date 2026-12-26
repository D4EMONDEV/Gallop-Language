let JOURS: string[2] = ["lundi", "mardi"];
let ZERO = 0;

method main() {
    var i = JOURS.length;
    if (ZERO != 0) { println("${1 / ZERO}"); } // jamais exécuté : ce n'est pas une erreur
    println(JOURS[i - 1]);
    println(JOURS[i]); //! indice 2 hors limites (longueur 2)
}
