let TAILLE = 3;
let JOURS: string[3] = ["lundi", "mardi", "mercredi"];
let QUITTER = 'q';
let ZERO = 0;
struct Boite { t: int[TAILLE]; }

method main() {
    TAILLE = 4; //! Tu ne peux pas changer « TAILLE » : c'est une constante.
    TAILLE++; //! Tu ne peux pas changer « TAILLE » : c'est une constante.
    JOURS[0] = "a"; //! Tu ne peux pas changer « JOURS » : c'est une constante.
    JOURS.sort(); //! « sort » modifie le tableau, mais « JOURS » est une constante.
    TAILLE(3); //! « TAILLE » est une constante, pas une méthode.
    println(JOURS[TAILLE]); //! La place 3 n'existe pas : celles d'un « string[3] » vont de 0 à 2.
    println(JOURS[TAILLE - 4]); //! La place -1 n'existe pas : celles d'un « string[3] » vont de 0 à 2.
    let b = Boite { t: [0; TAILLE + 1] }; //! Pour le champ « t », un « int[3] » attend 3 valeurs, et tu en donnes 4.
    let c: float = TAILLE / 2.0; //! Pour la variable « c », j'attendais un « float », et tu donnes un « double ». Solution : convertis-le avec « float(...) ».
    let d = ["q": 1, "${QUITTER}": 2, JOURS[0]: 3];
    let e = [QUITTER: 1, 'q': 2]; //! Cette clé est déjà présente plus haut.
    let TAILLE = "a";
    let f: int = TAILLE; //! Pour la variable « f », j'attendais un « int », et tu donnes un « string ».
    TAILLE(3); //! « TAILLE » est une variable, pas une méthode.
    println("${ZERO.x}"); //! « int » n'a pas de champs.
}
