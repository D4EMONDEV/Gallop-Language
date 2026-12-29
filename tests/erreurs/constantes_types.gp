let A = null; //! Une constante a toujours une valeur, jamais null.
let B: int? = 1; //! Une constante a toujours une valeur : son type ne peut pas être « int? ».
let C: int?[2] = [1, 2]; //! Une constante a toujours une valeur : son type ne peut pas être « int?[2] ».
let D: int[2][2] = [[1, 2], [3]]; //! Pour un élément de tableau, un « int[2] » attend 2 valeurs, et tu en donnes 1.
let E = [[0; 200]; 200]; //! « int[200][200] » est trop grand : un tableau de taille fixe contient au plus 16384 valeurs. Solution : utilise un tableau extensible, écrit avec « [] ».
let F: int[1] = if (true) [1] else [2, 3]; //! Pour la constante « F », un « int[1] » attend 1 valeur, et tu en donnes 2.
let G: string[] = ["a"]; //! « string[] » est un tableau extensible, et une constante a une taille fixe. Solution : écris « string[3] », ou retire le type, et je compterai.
let H: Point = 1; //! Une constante ne contient pas de « Point ». Pourquoi : c'est un nombre, un texte, un char, un bool, une suite, un cas d'enum sans données ou un tableau de taille fixe de ces valeurs.
let I: Point[3] = [1, 2, 3]; //! Une constante ne contient pas de « Point ». Pourquoi : c'est un nombre, un texte, un char, un bool, une suite, un cas d'enum sans données ou un tableau de taille fixe de ces valeurs.
let J: int[string] = 1; //! Une constante ne contient pas de « int[string] ». Pourquoi : c'est un nombre, un texte, un char, un bool, une suite, un cas d'enum sans données ou un tableau de taille fixe de ces valeurs.
let K = [[], []]; //! Un tableau constant contient au moins une valeur. Pourquoi : sa taille ne change jamais.
let L = Forme.Cercle(1.0); //! « Cercle » transporte des données, et une constante ne contient qu'un cas sans données.
let M = Forme.Cercle; //! « Cercle » transporte des données, et une constante ne contient qu'un cas sans données.
let N: float = 1.0 / TIERS; //! Pour la constante « N », j'attendais un « float », et tu donnes un « double ». Solution : convertis-le avec « float(...) ».
let O: int[2] = [1, 2, 3]; //! Pour la constante « O », un « int[2] » attend 2 valeurs, et tu en donnes 3.
let P: void = 1; //! « void » ne sert que comme type de retour d'une méthode.
let Q: Inconnu = 1; //! Je ne connais pas le type « Inconnu ».
let R: int[20000] = [0; 20000]; //! « int[20000] » est trop grand : un tableau de taille fixe contient au plus 16384 valeurs. Solution : utilise un tableau extensible, écrit avec « [] ».
let S = "a" + 1; //! « + » ne s'applique pas à un « string » et un « int ». Solution : mets la valeur dans le texte, « "${...}" ».
let TIERS = 1.0 / 3;
struct Point { x: int; }
enum Forme { Cercle(r: double), Vide }
method main() {}
