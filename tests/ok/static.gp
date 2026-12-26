// Les membres « static » : ils appartiennent au type, pas à chacun de ses objets.
let DOUBLE = Joueur.MAX * 2;            // une constante d'un type sert partout, avant même sa déclaration

class Joueur {
    static let MAX = 3;
    static let CASES = MAX * MAX;       // l'ordre ne compte pas, le nom seul suffit
    static let NOMS: string[2] = ["Zoé", "Tom"];
    private static var total: int = 0;
    static var dernier: Joueur? = null;
    static var tous: Joueur[] = [];
    static weak var suivi: Joueur?;     // null au départ, comme un champ

    let nom: string;
    let numero: int = suivant();        // une valeur par défaut peut s'en servir
    let grille: int[MAX][CASES] = [[1; CASES]; MAX];

    constructor(nom: string) {
        this.nom = nom;
        total++;
        dernier = this;
        tous.push(this);
    }

    private static method(int) suivant() { return total + 1; }
    static method(bool) complet() { return total >= MAX; }
    static method(Joueur) creer(nom: string) { return Joueur(nom); }
    static method(Joueur) creer(rang: int) { return creer(NOMS[rang]); }    // une surcharge appelle l'autre
    static method(string) resume() { return tous.map(j => j.texte()).join(", "); }
    static method oublie() { dernier = null; tous = []; total = 0; }
    method(string) texte() { return "${nom} ${numero}/${total}${if (complet()) " complet" else ""}"; }
    method(int) masque(total: int) { let MAX = 10; return total + MAX + Joueur.total + Joueur.MAX; }
}

struct Point {
    x: int;
    y: int = Point.PAS;
    static let PAS = 5;
    static var crees: int = 0;
    static var dernier: Point? = null;
    static var tous: Point[] = [];
    static method(Point) en(x: int) {
        crees++;
        let p = Point { x: x };
        dernier = p;
        tous.push(p);
        return p;
    }
    method avance() { x += PAS; crees += 100; }     // modifie la struct, et le champ commun
}

enum Sens {
    Nord, Est, Sud, Ouest
    static let DEPART = Sens.Sud;
    static let TOUS: Sens[4] = [Sens.Nord, Sens.Est, Sens.Sud, Sens.Ouest];
    static var actuel: Sens = DEPART;
    static method(Sens?) lire(texte: string) { return TOUS.find(s => "${s}" == texte); }
    static method tourne() { actuel = actuel.suivant(); }
    method(Sens) suivant() { return match (this) { Nord => Sens.Est; Est => Sens.Sud; DEPART => Sens.Ouest; else => Sens.Nord; }; }
}

enum Forme {
    Rond(rayon: int), Vide
    static var defaut: Forme = Forme.Vide;
    static method(Forme) grande() { return Forme.Rond(100); }
}

class Reglages {
    static var volume: int = 3 * 2;
    static var taux: float = 1;
    static var note: double? = 12;
    static var titre: string = "Gallop ${1 + 1}";
    static var lettre: char = 'g';
    static var actif: bool = !false;
    static var scores: int[string] = ["Zoé": 12, "Tom": Joueur.MAX];
    static var pages: string[string] = [];
    static var parNom: int[][string] = ["a": [1, 2], "b": []];
    static var grille: int[2][3] = [[7; 3]; 2];
    static var lignes: string[][] = [["a"], [], ["b", "c"]];
    static var zeros: int[] = [0; 20000];
    static var cases: int?[4] = [null; 4];
    static var mixte: double[] = [1, 2.5];
    static var action: ((int) => int)? = null;
    static var choix: string = if (Joueur.MAX > 2) "grand" else "petit";
    static var peutEtre: int[]? = null;
    static var liste: int[]? = [4, 5];
}

class Compteur {
    static var valeur: int = 0;
    static method(int) prochain() { valeur++; return valeur; }
    static method(() => int) lecteur() { return () => valeur; }
}

method(int) triple(x: int) { return x * 3; }

method valeurs() {
    println("${Reglages.volume} ${Reglages.taux} ${Reglages.note!} ${Reglages.titre} ${Reglages.lettre} ${Reglages.actif}");
    println("${Reglages.scores["Zoé"]!} ${Reglages.scores["Tom"]!} ${Reglages.pages.length} ${Reglages.parNom["a"]![1]}");
    println("${Reglages.grille[1][2]} ${Reglages.lignes.map(l => l.join("+")).join("|")} ${Reglages.zeros.length}");
    println("${Reglages.cases[3] == null} ${Reglages.mixte[0]} ${Reglages.choix} ${Reglages.peutEtre == null}");
    println("${Reglages.liste!.length} ${Reglages.action == null}");
}

method changements() {
    Reglages.volume += 4;
    Reglages.volume--;
    Reglages.titre += "!";
    Reglages.titre += '?';
    Reglages.titre += Reglages.titre;
    Reglages.note = null;
    Reglages.scores["Ana"] = 1;
    Reglages.grille[0][1] *= 6;
    Reglages.zeros[19999]++;
    Reglages.cases[1] = 8;
    Reglages.lignes[1].push("z");
    Reglages.action = triple;
    println("${Reglages.volume} ${Reglages.titre} ${Reglages.note == null} ${Reglages.scores.length}");
    println("${Reglages.grille[0][1]} ${Reglages.zeros[19999]} ${Reglages.cases[1]!} ${Reglages.lignes[1][0]}");
    println("${Reglages.action!(5)}");
    let table = Reglages.grille;            // une copie, comme pour toute variable
    Reglages.grille[0][0] = 99;
    println("${table[0][0]} ${Reglages.grille[0][0]}");
    Reglages.grille[0].sort();              // sur place
    println("${Reglages.grille[0][0]} ${Reglages.grille[0][2]}");
    let pages = Reglages.pages;             // le même dictionnaire
    pages["x"] = "y";
    println("${Reglages.pages.length}");
    for (let x in Reglages.mixte) { Reglages.mixte = []; printf("${x} "); }    // parcourt celui du départ
    println("${Reglages.mixte.length}");
    for (let nom, n in Reglages.scores) { printf("${nom}=${n} "); }
    println("");
}

method fonctions() {
    let lire = Compteur.lecteur();
    let prochain = Compteur.prochain;       // une méthode « static » est une valeur comme une autre
    prochain();
    let ajoute = () => { Compteur.valeur += 10; };
    ajoute();
    println("${lire()} ${prochain()} ${[1, 2].map(x => x + Compteur.prochain())[1]} ${Compteur.valeur}");
    let sens = ["Est", "Rien"].map(Sens.lire);
    println("${sens[0]!} ${sens[1] == null}");
}

method(string) nombre(x: int) {
    return match (x) { Joueur.MAX => "trois"; Joueur.CASES, DOUBLE => "neuf ou six"; else => "autre"; };
}

method main() {
    println("${Joueur.MAX} ${Joueur.CASES} ${DOUBLE} ${Joueur.NOMS.length} ${Joueur.complet()} ${Joueur.dernier == null}");
    let lea = Joueur("Léa");
    let tom = Joueur.creer(1);
    println(Joueur.resume());
    Joueur.suivi = Joueur.creer("Bob");
    println("${lea.texte()} ; ${Joueur.dernier!.nom} ; ${Joueur.suivi!.nom} ; ${tom.masque(1000)} ; ${lea.grille.length}");
    Joueur.oublie();
    println("${Joueur.suivi == null} ${Joueur.tous.length} ${Joueur.complet()} ${lea.texte()}");

    var p = Point.en(1);
    p.avance();
    println("${p.x} ${p.y} ${Point.crees} ${Point.dernier!.x} ${Point.tous[0].x}");
    Point.tous[0].avance();
    println("${Point.tous[0].x} ${Point.crees}");

    Sens.tourne();
    println("${Sens.actuel} ${Sens.DEPART} ${Sens.lire("Nord")!} ${Sens.TOUS.length}");
    println(match (Forme.defaut) { Rond(r) => "rond ${r}"; Vide => "vide"; });
    Forme.defaut = Forme.grande();
    println(match (Forme.defaut) { Rond(r) => "rond ${r}"; Vide => "vide"; });

    valeurs();
    changements();
    fonctions();
    println("${nombre(3)}, ${nombre(9)}, ${nombre(6)}, ${nombre(4)}");
    let t: int[Joueur.MAX][Point.PAS] = [[2; Point.PAS]; Joueur.MAX];
    println("${t.length} ${t[0].length}");
}
