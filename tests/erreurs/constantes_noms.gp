import constantes_noms.voisin;
import constantes_noms.tiers;

let TAILLE = 3;
let TAILLE = 4; //! la constante « TAILLE » est déjà définie
let Point = 1; //! « Point » est déjà le nom d'un type
let calcule = 1; //! « calcule » est déjà le nom d'une méthode
let println = 1; //! « println » est une méthode intégrée et ne peut pas être redéfinie
let DOUBLE = 1;
let MELEE = 1;
let RAPPORT = 0.5;
let VIDE = 0;
let a = DOUBLE; //! « DOUBLE » est déclaré dans constantes_noms.gp et dans constantes_noms/voisin.gp ; renommez le vôtre, ou précisez pour l'autre : voisin.DOUBLE
let b = MELEE; //! « MELEE » est déclaré dans constantes_noms.gp et dans constantes_noms/voisin.gp ; renommez le vôtre, ou précisez pour l'autre : voisin.MELEE
let c = CACHEE; //! nom inconnu « CACHEE » ; ce nom est « private » dans constantes_noms/voisin.gp
let d = LOIN; //! nom inconnu « LOIN » ; ce nom vient de constantes_noms/loin.gp : ajoutez « import constantes_noms.loin; »

let e = SEULE + ABSENTE; //! nom inconnu « ABSENTE »
struct Point { x: int; }
method calcule() {}
method types(
    e: TAILLE, //! « TAILLE » est une constante, pas un type
    f: int[RAPPORT], //! la taille d'un tableau est un « int » ; « RAPPORT » est de type « double »
    g: int[VIDE], //! un tableau de taille fixe a au moins une case ; « VIDE » vaut 0
    h: int[2][absent], //! « absent » n'est ni un type, ni une constante ; la taille d'un tableau est un nombre, ou un « let » écrit en dehors des méthodes
    i: int[LOIN], //! nom inconnu « LOIN » ; ce nom vient de constantes_noms/loin.gp : ajoutez « import constantes_noms.loin; »
    j: int[DOUBLE], //! « DOUBLE » est déclaré dans constantes_noms.gp et dans constantes_noms/voisin.gp ; renommez le vôtre, ou précisez pour l'autre : voisin.DOUBLE
    k: int[Genre], //! « Genre » est déclaré dans constantes_noms/voisin.gp et dans constantes_noms/tiers.gp ; précisez : voisin.Genre ou tiers.Genre
    l: int[TAILLE?]) {} //! « TAILLE » est une constante, pas un type
method motifs(n: int) {
    match (n) { LOIN => {} else => {} } //! un motif sur « int » est une valeur ou une constante ; « LOIN » n'en est pas une ; ce nom vient de constantes_noms/loin.gp : ajoutez « import constantes_noms.loin; »
}
method main() {}
