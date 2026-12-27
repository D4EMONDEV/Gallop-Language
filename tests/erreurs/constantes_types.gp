let A = null; //! une constante a toujours une valeur, jamais null
let B: int? = 1; //! une constante a toujours une valeur : son type ne peut pas être « int? »
let C: int?[2] = [1, 2]; //! une constante a toujours une valeur : son type ne peut pas être « int?[2] »
let D: int[2][2] = [[1, 2], [3]]; //! « int[2] » attend 2 valeurs, 1 reçue
let E = [[0; 200]; 200]; //! « int[200][200] » est trop grand : un tableau de taille fixe contient au plus 16384 valeurs
let F: int[1] = if (true) [1] else [2, 3]; //! « int[1] » attend 1 valeur, 2 reçues
let G: string[] = ["a"]; //! « string[] » est un tableau extensible ; dans une constante, sa taille est fixe : string[3], ou sans type, let NOM = [...], et elle est comptée
let H: Point = 1; //! une constante est un nombre, un texte, un char, un bool, une suite, un cas d'enum sans données ou un tableau de taille fixe de ces valeurs, pas « Point »
let I: Point[3] = [1, 2, 3]; //! de ces valeurs, pas « Point »
let J: int[string] = 1; //! de ces valeurs, pas « int[string] »
let K = [[], []]; //! un tableau constant contient au moins une valeur, car sa taille ne change jamais
let L = Forme.Cercle(1.0); //! « Cercle » transporte des données ; une constante ne contient qu'un cas sans données
let M = Forme.Cercle; //! « Cercle » transporte des données ; une constante ne contient qu'un cas sans données
let N: float = 1.0 / TIERS; //! constante « N » : « float » attendu, « double » reçu ; conversion explicite : float(...)
let O: int[2] = [1, 2, 3]; //! constante « O » : « int[2] » attend 2 valeurs, 3 reçues
let P: void = 1; //! « void » n'est valide que comme type de retour
let Q: Inconnu = 1; //! type inconnu « Inconnu »
let R: int[20000] = [0; 20000]; //! « int[20000] » est trop grand : un tableau de taille fixe contient au plus 16384 valeurs
let S = "a" + 1; //! « + » ne s'applique pas à « string » et « int » ; utilisez l'interpolation
let TIERS = 1.0 / 3;
struct Point { x: int; }
enum Forme { Cercle(r: double), Vide }
method main() {}
