// Plusieurs fichiers annoncent le même fichier C, qui n'est donné qu'une fois au compilateur.
import c_fichiers.compteur;
import c_fichiers.outils.trois;

extern "c_fichiers/compteur.c" {
    method(int) suivant();
}

extern "c_fichiers/./compteur.c" { let DEPART: int; }

method main() {
    println("${suivant()} ${deux()} ${tripler(suivant())} ${DEPART} ${Carre { cote: 3 }.aire()} ${agrandir(Forme { cote: 4 })} ${interne()}");
}
