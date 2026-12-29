// Les clés qui sont des objets.
interface Animal { }
class Chien implements Animal { let nom: string; }
class Chat implements Animal { }
class Seul { }
struct Niche { hote: Chien; }
struct Chenil { hotes: Chien[]; }
exception Oups { }

method clesPossibles(a: int[Chien], b: int[Animal], c: int[Niche], d: int[Oups]) { }
method clesImpossibles(a: int[Chien?], b: int[Chien[]], c: int[Chenil], d: int[int[Chien]]) { } //! Un « Chien? » ne peut pas servir de clé de dictionnaire. Solution : utilise un string, un int, un char, un bool, un enum sans données, une classe, ou une struct faite de ces types. | Un « Chien[] » ne peut pas servir de clé de dictionnaire. Solution : utilise un string, un int, un char, un bool, un enum sans données, une classe, ou une struct faite de ces types. | Un « Chenil » ne peut pas servir de clé de dictionnaire : le champ « hotes » est de type « Chien[] ». | Un « int[Chien] » ne peut pas servir de clé de dictionnaire. Solution : utilise un string, un int, un char, un bool, un enum sans données, une classe, ou une struct faite de ces types.

method main() {
    let rex = Chien { nom: "Rex" };
    let peut: Chien? = if (random() < 0.5) rex else null;
    let points: int[Chien] = [rex: 1];
    println(points); //! Je ne sais pas afficher un « int[Chien] ». Solution : ajoute « method(string) toString() » à « Chien ».
    println("${points}"); //! Je ne sais pas afficher un « int[Chien] ». Solution : ajoute « method(string) toString() » à « Chien ».
    println(points["Rex"] ?? 1); //! Pour la clé, j'attendais un « Chien », et tu donnes un « string ».
    points[Chat { }] = 2; //! Pour la clé, j'attendais un « Chien », et tu donnes un « Chat ».
    println(points[peut] ?? 0); //! Pour la clé, j'attendais un « Chien », mais « peut », de type « Chien? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?? » ou « ! ».
    let a = [peut: 1]; //! Un « Chien? » ne peut pas servir de clé de dictionnaire. Solution : utilise un string, un int, un char, un bool, un enum sans données, une classe, ou une struct faite de ces types.
    let b = [rex: 1, Seul { }: 2]; //! Les clés d'un dictionnaire doivent avoir le même type, et tu mélanges « Chien » et « Seul ». Pourquoi : ils n'ont aucune interface en commun.
    let c = [rex: 1, Chat { }: 2]; //! Je n'arrive pas à deviner le type commun à « Chien » et « Chat ». Solution : écris-le, « c: int[Animal] = ... ».
    let d = [Chat { }: "a", rex: "b", Seul { }: "c"]; //! Les clés d'un dictionnaire doivent avoir le même type, et tu mélanges « Chat » et « Seul ». Pourquoi : ils n'ont aucune interface en commun.
    let e = [rex: [rex], Chat { }: [Chat { }]]; //! Je n'arrive pas à deviner le type commun à « Chien » et « Chat ». Solution : écris-le, « e: Animal[][Animal] = ... ».
    let animaux: int[Animal] = points; //! Pour la variable « animaux », j'attendais un « int[Animal] », et tu donnes un « int[Chien] ».
    let bons: int[Animal] = [rex: 1, Chat { }: 2];
    println(toJson(points)); //! « toJson » ne sait pas écrire « int[Chien] », dont les clés sont de type « Chien ».
    let f: int[Chien] = fromJson("{}"); //! « fromJson » ne sait pas lire « int[Chien] », dont les clés sont de type « Chien ».
    try { throw Oups { }; } catch (x) { let g = [x: 1]; } //! Un « exception » ne peut pas servir de clé de dictionnaire. Solution : utilise un string, un int, un char, un bool, un enum sans données, une classe, ou une struct faite de ces types.
    println(points.map(x => x)); //! « int[Chien] » n'a pas de méthode « map ».
}
