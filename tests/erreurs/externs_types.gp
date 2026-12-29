// Les types que le C ne connaît pas.
extern "stdio.h" {
    class FILE;
    class Autre;
    struct Point { x: double; nom: string; }
    struct Zone { coin: Point; notes: int[2]; f: FILE?; }
    struct Fautes { t: int[]; f: (int) => int; m: int[string]; p: Point?; u: Forme; v: int[2][3]; w: Joueur[2]; n: int?; } //! « int[] » ne passe pas en C : le C ne dit pas combien un tableau a d'éléments. Solution : donne-lui plutôt un tableau à remplir. | « (int) => int » ne passe pas en C : une fonction ne peut qu'être donnée au C, comme argument. | « int[string] » ne passe pas en C : ce type n'existe que dans Gallop. | « Point? » ne passe pas en C : le champ contient une adresse. Solution : écris une classe à la place de cette struct. | « Forme » ne passe pas en C : ce type n'existe que dans Gallop. | « int[2][3] » ne passe pas en C : un tableau n'y a qu'une dimension. | « Joueur[2] » ne passe pas en C : ce type n'existe que dans Gallop. | « int? » ne passe pas en C : seuls un texte, un objet du C, une struct du C ou une fonction peuvent y être null.
    let NOMBRE: int;
    let TITRE: string;
    let TABLE: int[]; //! « int[] » ne passe pas en C : le C ne dit pas combien un tableau a d'éléments. Solution : donne-lui plutôt un tableau à remplir.
    let ZONE: Zone;
    let QUATRE: int[4]; //! « int[4] » ne passe pas en C : le C reçoit l'adresse des éléments. Solution : écris « int[] ».
    let RIEN: void; //! « void » ne sert que comme type de retour d'une méthode.
    let NUL: int?; //! « int? » ne passe pas en C : seuls un texte, un objet du C, une struct du C ou une fonction peuvent y être null.
}

enum Forme { Rond, Carre }
class Boite<T> { let x: T; }
class Joueur { let nom: string; }

method main() { }
