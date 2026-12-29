import constantes_noms.voisin;
import constantes_noms.tiers;

let TAILLE = 3;
let TAILLE = 4; //! La constante « TAILLE » existe déjà. Solution : donne un autre nom à celle-ci.
let Point = 1; //! « Point » est déjà le nom d'un type.
let calcule = 1; //! « calcule » est déjà le nom d'une méthode.
let println = 1; //! « println » est déjà une méthode de Gallop. Solution : choisis un autre nom.
let DOUBLE = 1;
let MELEE = 1;
let RAPPORT = 0.5;
let VIDE = 0;
let a = DOUBLE; //! « DOUBLE » est déclaré dans constantes_noms.gp et dans constantes_noms/voisin.gp : je ne sais pas lequel choisir. Solution : renomme le tien, ou écris « voisin.DOUBLE » pour l'autre.
let b = MELEE; //! « MELEE » est déclaré dans constantes_noms.gp et dans constantes_noms/voisin.gp : je ne sais pas lequel choisir. Solution : renomme le tien, ou écris « voisin.MELEE » pour l'autre.
let c = CACHEE; //! Je ne connais pas le nom « CACHEE ». Pourquoi : ce nom est « private » dans constantes_noms/voisin.gp.
let d = LOIN; //! Je ne connais pas le nom « LOIN ». Pourquoi : ce nom vient de constantes_noms/loin.gp. Solution : ajoute « import constantes_noms.loin; ».

let e = SEULE + ABSENTE; //! Je ne connais pas le nom « ABSENTE ».
struct Point { x: int; }
method calcule() {}
method types(
    e: TAILLE, //! « TAILLE » est une constante, pas un type.
    f: int[RAPPORT], //! La taille d'un tableau est un « int », et « RAPPORT » est un « double ».
    g: int[VIDE], //! Un tableau de taille fixe a au moins une case, et « VIDE » vaut 0.
    h: int[2][absent], //! « absent » n'est ni un type, ni une constante. Solution : la taille d'un tableau est un nombre, ou un « let » écrit en dehors des méthodes.
    i: int[LOIN], //! Je ne connais pas le nom « LOIN ». Pourquoi : ce nom vient de constantes_noms/loin.gp. Solution : ajoute « import constantes_noms.loin; ».
    j: int[DOUBLE], //! « DOUBLE » est déclaré dans constantes_noms.gp et dans constantes_noms/voisin.gp : je ne sais pas lequel choisir. Solution : renomme le tien, ou écris « voisin.DOUBLE » pour l'autre.
    k: int[Genre], //! « Genre » est déclaré dans constantes_noms/voisin.gp et dans constantes_noms/tiers.gp : je ne sais pas lequel choisir. Solution : écris « voisin.Genre » ou « tiers.Genre ».
    l: int[TAILLE?]) {} //! « TAILLE » est une constante, pas un type.
method motifs(n: int) {
    match (n) { LOIN => {} else => {} } //! Ici, un cas est une valeur de type « int » ou une constante, et « LOIN » n'en est pas une. Pourquoi : ce nom vient de constantes_noms/loin.gp. Solution : ajoute « import constantes_noms.loin; ».
}
method main() {}
