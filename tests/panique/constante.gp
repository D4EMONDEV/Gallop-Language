let JOURS: string[2] = ["lundi", "mardi"];
let ZERO = 0;

method main() {
    var i = JOURS.length;
    if (ZERO != 0) { println("${1 / ZERO}"); } // jamais exécuté : ce n'est pas une erreur
    println(JOURS[i - 1]);
    println(JOURS[i]); //! constante.gp:8:13 La place 2 n'existe pas : le tableau a 2 éléments, de 0 à 1.
}
