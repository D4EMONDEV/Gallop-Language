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
class Carte { let avant: int[Apres] = []; let faux: int[Tard] = []; } //! « Tard » ne peut pas servir de clé de dictionnaire : le champ « d » est de type « double »
struct Apres { p: Point; }
struct Tard { d: double; }

method f(
    a: int[Mesure], //! « Mesure » ne peut pas servir de clé de dictionnaire : le champ « valeur » est de type « double »
    b: int[Ville], //! le champ « mesure » est de type « Mesure », dont le champ « valeur » est de type « double »
    c: int[Peut], //! le champ « x » est de type « int? »
    d: int[Equipe], //! le champ « scores » est de type « int[] »
    e: int[Coin], //! le champ « ou » est de type « int[2] »
    g: int[Dessin], //! le champ « forme » est de type « Forme »
    h: int[Chenil], //! le champ « t » est de type « K[] »
    i: int[Forme], //! une clé de dictionnaire est de type string, int, char, bool, enum sans données, classe, ou struct faite de ces types, pas « Forme »
    j: int[K[]] //! enum sans données, classe, ou struct faite de ces types, pas « K[] »
) {}

method main() {
    let m = [Mesure { valeur: 1 }: 2]; //! « Mesure » ne peut pas servir de clé
    let d: int[Point] = [];
    d["a"] = 1; //! clé : « Point » attendu, « string » reçu
    d[Point { x: 1, y: 2 }] = 1;
    println(d.contains(Apres { p: Point { x: 1, y: 2 } })); //! « Point » attendu, « Apres » reçu
}
