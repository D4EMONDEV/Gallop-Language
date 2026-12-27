let T = [[1], [2, 3]];
let A = [[], []]; //! un tableau constant contient au moins une valeur, car sa taille ne change jamais
let B: int[][] = [[1], [2, 3]]; //! « int[][] » est un tableau extensible ; dans une constante, sa taille est fixe : int[][3], ou sans type, let NOM = [...], et elle est comptée
let C: int[][3] = [[1], [2, 3]]; //! constante « C » : « int[][3] » attend 3 valeurs, 2 reçues
let D: int?[][2] = [[1], [2, 3]]; //! une constante a toujours une valeur : son type ne peut pas être « int?[][2] »
let E = [[1], null]; //! une constante a toujours une valeur, jamais null
let F = T[2]; //! indice 2 hors limites : ceux d'un « int[][2] » vont de 0 à 1
let G = T[1][5]; //! indice 5 hors limites (longueur 2)
let H = [[1], ["a", "b"]]; //! les éléments d'un tableau doivent avoir le même type : « int[] » et « string[] »
let I = [[1..3], [2..4, 5..6]]; //! une constante est une seule suite, pas un tableau de suites
class Niveau { static let MURS = [["a"], ["b", "c"]]; }
method f() {
    T[1].push(3); //! « push » modifie le tableau, mais « T » est une constante
    T[0].sort(); //! « sort » modifie le tableau, mais « T » est une constante
    T[1].pushInt(1, 2); //! « pushInt » modifie le tableau, mais « T » est une constante
    Niveau.MURS[1].clear(); //! « clear » modifie le tableau, mais « Niveau.MURS » est une constante
    T[1][0] = 5; //! « T » est une constante et n'est pas modifiable
    T[1][0]++; //! « T » est une constante et n'est pas modifiable
    T[1] = [2]; //! « T » est une constante et n'est pas modifiable
    Niveau.MURS[0][0] += "x"; //! « Niveau.MURS » est déclaré avec « let » et n'est pas modifiable
    T.push([1]); //! « push » change la longueur, mais un « int[][2] » a toujours 2 éléments
    let l = T[1];
    l.push(3);
}
