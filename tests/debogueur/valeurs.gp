struct Point { x: int; y: double; }
struct Case { x: int; y: int; }
struct Boite<T> { contenu: T; petit: float; oui: bool; suite: Point?; }
enum Forme { Rond(rayon: int), Carre(cote: double, nom: string), Vide }
enum Direction { Nord, Sud }
exception Oups { raison: string; n: int; }

interface Animal { method(string) cri(); }
abstract class Bete implements Animal {
    let nom: string;
    weak var ami: Bete? = null;
    abstract method(string) cri();
}
class Chien extends Bete { let os: int; override method(string) cri() { return "ouaf"; } }
class Chat extends Bete { let vies: int = 9; override method(string) cri() { return "miaou"; } }
class Noeud { let valeur: int; var suivant: Noeud? = null; }
class Total { static var jeux: int = 3; static var noms: string[] = ["a"]; }

let LIMITE = 4;

method(int) dedans(self: int, chien: Chien) {
    for (let k in 0..<1) {
        let chien = self + chien.os;
        return chien;                           // nom caché
    }
    return 0;
}

method main() {
    let entier = -7; let grand = 9223372036854775807; let vrai = true; let pi = 3.5; let simple: float = 0.1;
    let lettre = 'é'; let retour = '\n'; let vide = ""; let texte = "Zoé dit \"oui\"\n";
    let long = "x".alignLeft(5000, '-');
    let point = Point { x: 1, y: 2.0 };
    let boite = Boite<string> { contenu: "a", petit: 1.5, oui: false, suite: Point { x: 3, y: 4.5 } };
    let sans = Boite<int?> { contenu: null, petit: 0.0, oui: true, suite: null };
    let formes = [Forme.Rond(3), Forme.Carre(1.5, "c"), Forme.Vide];
    let forme: Forme? = Forme.Rond(8); let aucune: Forme? = null;
    let sens = Direction.Sud; let peutEtre: Direction? = Direction.Nord; let nulle: Direction? = null;
    let sept: int? = 7; let rien: int? = null; let mot: string? = "mot"; let absent: string? = null;
    let ages = ["Zoé": 9, "Max": 12, "Léa": 7];
    ages.remove("Max");
    let parCase = [Case { x: 1, y: 2 }: "un"]; let videMap: int[string] = [];
    let grille: int[2][3] = [[1, 2, 3], [4, 5, 6]];
    let nombres: int[] = []; for (let i in 0..<250) { nombres.push(i * i); }
    let options: int?[] = [1, null];
    let rex = Chien { nom: "Rex", os: 2 }; let mina = Chat { nom: "Mina" };
    rex.ami = mina;
    let animaux: Animal[] = [rex, mina]; let bete: Bete = mina; let parti: Bete? = null;
    let boucle = Noeud { valeur: 1 }; boucle.suivant = boucle;
    let deux = Noeud { valeur: 2, suivant: Noeud { valeur: 3 } };
    let doubler = (n: int) => n * 2;
    var partagee = 5;
    let change = () => {
        partagee += LIMITE;                     // dans la fonction
    };
    change();
    Total.jeux++; Total.noms.push("b");
    println(dedans(1, rex));
    if (entier < 0) { let bloc = 1; println(bloc); }
    try { throw Oups { raison: "non", n: partagee }; }
    catch (e: Oups) {
        println(e.n);                           // attrapée
    }
    try { throw Oups { raison: "non", n: 2 }; }
    catch (e) {
        println("une erreur");                  // n'importe laquelle
    }
    println(doubler(partagee) + sept!);          // tout
    boucle.suivant = null;
}
