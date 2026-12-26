// Les clés qui sont des objets.
interface Animal { }
class Chien implements Animal { let nom: string; }
class Chat implements Animal { }
class Seul { }
struct Niche { hote: Chien; }
struct Chenil { hotes: Chien[]; }
exception Oups { }

method clesPossibles(a: int[Chien], b: int[Animal], c: int[Niche], d: int[Oups]) { }
method clesImpossibles(a: int[Chien?], b: int[Chien[]], c: int[Chenil], d: int[int[Chien]]) { } //! une clé de dictionnaire est de type string, int, char, bool, enum sans données, classe, ou struct faite de ces types, pas « Chien? » | une clé de dictionnaire est de type string, int, char, bool, enum sans données, classe, ou struct faite de ces types, pas « Chien[] » | « Chenil » ne peut pas servir de clé de dictionnaire : le champ « hotes » est de type « Chien[] » | une clé de dictionnaire est de type string, int, char, bool, enum sans données, classe, ou struct faite de ces types, pas « int[Chien] »

method main() {
    let rex = Chien { nom: "Rex" };
    let peut: Chien? = if (random() < 0.5) rex else null;
    let points: int[Chien] = [rex: 1];
    println(points); //! une valeur de type « int[Chien] » ne peut pas être affichée ; ajoutez « method(string) toString() » à « Chien »
    println("${points}"); //! une valeur de type « int[Chien] » ne peut pas être affichée ; ajoutez « method(string) toString() » à « Chien »
    println(points["Rex"] ?? 1); //! clé : « Chien » attendu, « string » reçu
    points[Chat { }] = 2; //! clé : « Chien » attendu, « Chat » reçu
    println(points[peut] ?? 0); //! clé : « Chien » attendu, mais cette valeur peut être null ; testez-la avec « != null », ou utilisez « ?? » ou « ! »
    let a = [peut: 1]; //! une clé de dictionnaire est de type string, int, char, bool, enum sans données, classe, ou struct faite de ces types, pas « Chien? »
    let b = [rex: 1, Seul { }: 2]; //! les clés d'un dictionnaire doivent avoir le même type : « Chien » et « Seul », qui n'ont aucune interface en commun
    let c = [rex: 1, Chat { }: 2]; //! le type commun à « Chien » et « Chat » ne se devine pas ; précisez-le : c: int[Animal] = ...
    let d = [Chat { }: "a", rex: "b", Seul { }: "c"]; //! les clés d'un dictionnaire doivent avoir le même type : « Chat » et « Seul », qui n'ont aucune interface en commun
    let e = [rex: [rex], Chat { }: [Chat { }]]; //! le type commun à « Chien » et « Chat » ne se devine pas ; précisez-le : e: Animal[][Animal] = ...
    let animaux: int[Animal] = points; //! variable « animaux » : « int[Animal] » attendu, « int[Chien] » reçu
    let bons: int[Animal] = [rex: 1, Chat { }: 2];
    println(toJson(points)); //! « toJson » ne sait pas écrire « int[Chien] », dont les clés sont de type « Chien »
    let f: int[Chien] = fromJson("{}"); //! « fromJson » ne sait pas lire « int[Chien] », dont les clés sont de type « Chien »
    try { throw Oups { }; } catch (x) { let g = [x: 1]; } //! une clé de dictionnaire est de type string, int, char, bool, enum sans données, classe, ou struct faite de ces types, pas « exception »
    println(points.map(x => x)); //! « int[Chien] » n'a pas de méthode « map »
}
