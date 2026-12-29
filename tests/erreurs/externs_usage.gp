// Ce que l'on ne peut pas faire de ce qui vient du C.
extern "stdio.h" {
    class FILE;
    class Autre;
    struct Point { x: double; nom: string; }
    struct Zone { coin: Point; notes: int[2]; f: FILE?; }
    let NOMBRE: int;
    let ZONE: Zone;
    method(FILE) ouvre(chemin: string, n: int);
    method(int) ouvre(chemin: string, n: int, m: int);
    method ferme(f: FILE);
    method range(f: (int) => int);
    method peutEtre(f: ((int) => void)?);
}

method main() {
    let f = ouvre("a", 1);
    let g = FILE { }; //! « FILE » est un objet du C : c'est une fonction du C qui le crée, et qui renvoie « FILE » ou « FILE? ».
    let h = FILE(); //! « FILE » est un objet du C : c'est une fonction du C qui le crée, et qui renvoie « FILE » ou « FILE? ».
    println("${f}"); //! Je ne sais pas afficher un « FILE ».
    println(f); //! Je ne sais pas afficher un « FILE ».
    f.lire(); //! « FILE » n'a pas de méthode « lire ».
    f.champ; //! « FILE » n'a pas de champ « champ ».
    let dico: int[FILE] = []; //! Un « FILE » ne peut pas servir de clé de dictionnaire. Solution : utilise un string, un int, un char, un bool, un enum sans données, une classe, ou une struct faite de ces types.
    let egal = f == f;
    let autre: Autre = f; //! Pour la variable « autre », j'attendais un « Autre », et tu donnes un « FILE ».
    let n: int = f; //! Pour la variable « n », j'attendais un « int », et tu donnes un « FILE ».
    ferme(null); //! Pour l'argument « f » de « ferme », j'attendais un « FILE », et tu donnes null. Solution : pour accepter null, déclare le type « FILE? ».
    ferme(3); //! Pour l'argument « f » de « ferme », j'attendais un « FILE », et tu donnes un « int ».
    ouvre("a"); //! Aucune méthode « ouvre » n'accepte (string).
    ouvre(3, 4); //! Aucune méthode « ouvre » n'accepte (int, int).
    NOMBRE = 3; //! « NOMBRE » vient du C. Solution : pour la changer, écris une fonction en C.
    NOMBRE(); //! « NOMBRE » est une constante, pas une méthode.
}
