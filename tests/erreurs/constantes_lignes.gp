let T = [[1], [2, 3]];
let A = [[], []]; //! Un tableau constant contient au moins une valeur. Pourquoi : sa taille ne change jamais.
let B: int[][] = [[1], [2, 3]]; //! « int[][] » est un tableau extensible, et une constante a une taille fixe. Solution : écris « int[][3] », ou retire le type, et je compterai.
let C: int[][3] = [[1], [2, 3]]; //! Pour la constante « C », un « int[][3] » attend 3 valeurs, et tu en donnes 2.
let D: int?[][2] = [[1], [2, 3]]; //! Une constante a toujours une valeur : son type ne peut pas être « int?[][2] ».
let E = [[1], null]; //! Une constante a toujours une valeur, jamais null.
let F = T[2]; //! La place 2 n'existe pas : celles d'un « int[][2] » vont de 0 à 1.
let G = T[1][5]; //! La place 5 n'existe pas : il y a 2 éléments, de 0 à 1.
let H = [[1], ["a", "b"]]; //! Les éléments d'un tableau doivent avoir le même type, et tu mélanges « int[] » et « string[] ».
let I = [[1..3], [2..4, 5..6]]; //! Une constante est une seule suite, pas un tableau de suites.
class Niveau { static let MURS = [["a"], ["b", "c"]]; }
method f() {
    T[1].push(3); //! « push » modifie le tableau, mais « T » est une constante.
    T[0].sort(); //! « sort » modifie le tableau, mais « T » est une constante.
    T[1].pushInt(1, 2); //! « pushInt » modifie le tableau, mais « T » est une constante.
    Niveau.MURS[1].clear(); //! « clear » modifie le tableau, mais « Niveau.MURS » est une constante.
    T[1][0] = 5; //! Tu ne peux pas changer « T » : c'est une constante.
    T[1][0]++; //! Tu ne peux pas changer « T » : c'est une constante.
    T[1] = [2]; //! Tu ne peux pas changer « T » : c'est une constante.
    Niveau.MURS[0][0] += "x"; //! Tu ne peux plus changer « Niveau.MURS » : il est déclaré avec « let ».
    T.push([1]); //! « push » change la longueur, mais un « int[][2] » a toujours 2 éléments. Solution : utilise un tableau extensible, écrit avec « [] ».
    let l = T[1];
    l.push(3);
}
