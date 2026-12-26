let TAILLE = 3;
let JOURS: string[3] = ["lundi", "mardi", "mercredi"];
let QUITTER = 'q';
let ZERO = 0;
struct Boite { t: int[TAILLE]; }

method main() {
    TAILLE = 4; //! « TAILLE » est une constante et n'est pas modifiable
    TAILLE++; //! « TAILLE » est une constante et n'est pas modifiable
    JOURS[0] = "a"; //! « JOURS » est une constante et n'est pas modifiable
    JOURS.sort(); //! « sort » modifie le tableau, mais « JOURS » est une constante
    TAILLE(3); //! « TAILLE » est une constante, pas une méthode
    println(JOURS[TAILLE]); //! indice 3 hors limites : ceux d'un « string[3] » vont de 0 à 2
    println(JOURS[TAILLE - 4]); //! indice -1 hors limites
    let b = Boite { t: [0; TAILLE + 1] }; //! « int[3] » attend 3 valeurs, 4 reçues
    let c: float = TAILLE / 2.0; //! « float » attendu, « double » reçu
    let d = ["q": 1, "${QUITTER}": 2, JOURS[0]: 3];
    let e = [QUITTER: 1, 'q': 2]; //! cette clé est déjà présente plus haut
    let TAILLE = "a";
    let f: int = TAILLE; //! « int » attendu, « string » reçu
    TAILLE(3); //! « TAILLE » est une variable, pas une méthode
    println("${ZERO.x}"); //! « int » n'a pas de champs
}
