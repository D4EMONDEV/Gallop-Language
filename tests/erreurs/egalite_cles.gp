// Une struct sert de clé si tous ses champs le peuvent.
struct Mesure { valeur: double; }
struct Ville { nom: string; mesure: Mesure; }
struct Peut { x: int?; }
struct Equipe { scores: int[]; }
struct Coin { ou: int[2]; }
enum Forme { Vide, Rond(r: double) }
struct Dessin { forme: Forme; }
class K { let t: int[] = []; }
struct Chenil { k: K; t: K[]; }
struct Point { x: int; y: int; }
class Carte { let avant: int[Apres] = []; let faux: int[Tard] = []; } //! Un « Tard » ne peut pas servir de clé de dictionnaire : le champ « d » est de type « double ».
struct Apres { p: Point; }
struct Tard { d: double; }

method f(
    a: int[Mesure], //! Un « Mesure » ne peut pas servir de clé de dictionnaire : le champ « valeur » est de type « double ».
    b: int[Ville], //! Un « Ville » ne peut pas servir de clé de dictionnaire : le champ « mesure » est de type « Mesure », dont le champ « valeur » est de type « double ».
    c: int[Peut], //! Un « Peut » ne peut pas servir de clé de dictionnaire : le champ « x » est de type « int? ».
    d: int[Equipe], //! Un « Equipe » ne peut pas servir de clé de dictionnaire : le champ « scores » est de type « int[] ».
    e: int[Coin], //! Un « Coin » ne peut pas servir de clé de dictionnaire : le champ « ou » est de type « int[2] ».
    g: int[Dessin], //! Un « Dessin » ne peut pas servir de clé de dictionnaire : le champ « forme » est de type « Forme ».
    h: int[Chenil], //! Un « Chenil » ne peut pas servir de clé de dictionnaire : le champ « t » est de type « K[] ».
    i: int[Forme], //! Un « Forme » ne peut pas servir de clé de dictionnaire. Solution : utilise un string, un int, un char, un bool, un enum sans données, une classe, ou une struct faite de ces types.
    j: int[K[]] //! Un « K[] » ne peut pas servir de clé de dictionnaire. Solution : utilise un string, un int, un char, un bool, un enum sans données, une classe, ou une struct faite de ces types.
) {}

method main() {
    let m = [Mesure { valeur: 1 }: 2]; //! Un « Mesure » ne peut pas servir de clé de dictionnaire : le champ « valeur » est de type « double ».
    let d: int[Point] = [];
    d["a"] = 1; //! Pour la clé, j'attendais un « Point », et tu donnes un « string ».
    d[Point { x: 1, y: 2 }] = 1;
    println(d.contains(Apres { p: Point { x: 1, y: 2 } })); //! Pour la clé de « contains », j'attendais un « Point », et tu donnes un « Apres ».
}
