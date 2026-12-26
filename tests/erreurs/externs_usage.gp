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
    let g = FILE { }; //! « FILE » est un objet du C : c'est une fonction du C qui le crée, et qui renvoie « FILE » ou « FILE? »
    let h = FILE(); //! « FILE » est un objet du C : c'est une fonction du C qui le crée, et qui renvoie « FILE » ou « FILE? »
    println("${f}"); //! une valeur de type « FILE » ne peut pas être affichée
    println(f); //! une valeur de type « FILE » ne peut pas être affichée
    f.lire(); //! « FILE » n'a pas de méthode « lire »
    f.champ; //! « FILE » n'a pas de champ « champ »
    let dico: int[FILE] = []; //! une clé de dictionnaire est de type string, int, char, bool, enum sans données, classe, ou struct faite de ces types, pas « FILE »
    let egal = f == f;
    let autre: Autre = f; //! variable « autre » : « Autre » attendu, « FILE » reçu
    let n: int = f; //! variable « n » : « int » attendu, « FILE » reçu
    ferme(null); //! argument « f » de « ferme » : « FILE » ne peut pas être null ; déclarez le type « FILE? »
    ferme(3); //! argument « f » de « ferme » : « FILE » attendu, « int » reçu
    ouvre("a"); //! aucune surcharge de « ouvre » n'accepte (string)
    ouvre(3, 4); //! aucune surcharge de « ouvre » n'accepte (int, int)
    NOMBRE = 3; //! « NOMBRE » vient du C, et se change par une fonction écrite en C
    NOMBRE(); //! « NOMBRE » est une constante, pas une méthode
}
