// Les types que le JSON ne sait pas représenter.
struct Point { x: int; y: int; }
struct Bouton { nom: string; action: () => void; }
struct Panneau { titre: string; boutons: Bouton[]; }
class Compte { let nom: string; constructor(nom: string) { this.nom = nom; } }
struct Equipe { chef: Compte?; }
class Cache { private var a: int = 1; protected var b: int = 1; weak var c: Cache? = null; }
class Muet { private var a: int = 1; }
class Fragile { private var cle: string; constructor() { cle = ""; } }
interface Animal { method(string) cri(); }
class Chien implements Animal { let nom: string = "Rex"; method(string) cri() { return "ouaf"; } }
class Robot implements Animal { let f: () => void = () => { }; method(string) cri() { return "bip"; } }
abstract class Base { let n: int = 1; abstract method f(); }
class Fille extends Base { override method f() { } }
enum Truc { A(f: () => int), B }

method(T) charge<T>(texte: string) { return fromJson<T>(texte); } //! « fromJson » ne sait pas lire « Panneau », dont le champ « boutons » est de type « Bouton[] », dont le champ « action » est de type « () => void ».

method main() {
    let t = "{}";
    fromJson<Bouton>(t);        //! « fromJson » ne sait pas lire « Bouton », dont le champ « action » est de type « () => void ».
    fromJson<Bouton[]?>(t);     //! « fromJson » ne sait pas lire « Bouton », dont le champ « action » est de type « () => void ».
    fromJson<Compte>(t);        //! « fromJson » ne sait pas lire « Compte », dont les objets se créent avec un constructeur.
    fromJson<Equipe>(t);        //! « fromJson » ne sait pas lire « Equipe », dont le champ « chef » est de type « Compte? », dont les objets se créent avec un constructeur.
    fromJson<Animal>(t);        //! « fromJson » ne sait pas lire « Animal », dont les objets sont de plusieurs classes possibles : le texte ne dit pas laquelle.
    fromJson<Base>(t);          //! « fromJson » ne sait pas lire « Base », dont les objets sont de plusieurs classes possibles : le texte ne dit pas laquelle.
    fromJson<Truc>(t);          //! « fromJson » ne sait pas lire « Truc », dont la donnée « f » de « A » est de type « () => int ».
    fromJson<int[Point]>(t);    //! « fromJson » ne sait pas lire « int[Point] », dont les clés sont de type « Point ».
    println(toJson(Cache { })); //! « toJson » ne sait pas écrire « Cache », dont aucun champ n'est visible : ils sont tous « private » ou « protected ».
    println(toJson(Muet { }));  //! « toJson » ne sait pas écrire « Muet », dont aucun champ n'est visible : ils sont tous « private ».
    let a: Animal = Chien { };
    println(toJson(a));         //! « toJson » ne sait pas écrire « Animal », dont certains objets sont de la classe « Robot », dont le champ « f » est de type « () => void ».
    let b: Base = Fille { };
    println(toJson(b));
    println(toJson([Point { x: 1, y: 2 }: 3])); //! « toJson » ne sait pas écrire « int[Point] », dont les clés sont de type « Point ».
    println(toJson(() => 3));   //! « toJson » ne sait pas écrire « () => int ».
    charge<Panneau>(t);
    charge<Point>(t);
}
