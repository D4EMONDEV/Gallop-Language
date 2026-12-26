// L'affichage d'une struct, d'un enum, d'un tableau ou d'un dictionnaire ressemble à ce qu'on écrit pour le créer.
struct Point { x: int; y: int; }
struct Joueur { nom: string; score: int = 0; c: char; b: bool; d: double; f: float; }
struct Rien {}
struct Compte { nom: string; private code: int = 7; private f: () => int = () => 1; }
struct Secret { private a: int = 1; }
enum Dir { Nord, Sud }
enum Cap { Est, Ouest method(string) toString() { return match (this) { Est => "vers l'est"; Ouest => "vers l'ouest"; }; } }
enum Forme { Vide, Rond(r: double), Carre(p: Point, nom: string?) }
enum Liste { Fin, Suite(v: int, reste: Liste) }
enum Chaine { Bout, Maillon(mot: string, reste: Chaine?) }
enum Arbre { Feuille, Branche(g: Arbre, v: int, d: Arbre) }
enum Noeud { N(v: int, fils: Noeud[]) }
struct Euros { n: int; method(string) toString() { return "${n} €"; } }
class Chien { let nom: string; var amis: Chien[] = []; method(string) toString() { return nom; } }
interface Animal { method(string) toString(); }
interface Bavard { method(string) dit(); method(string) toString() { return "je dis " + dit(); } }
class Chat implements Animal, Bavard { method(string) dit() { return "miaou"; } override method(string) toString() { return "chat"; } }
class Coq implements Bavard { method(string) dit() { return "cocorico"; } }
class Oie implements Animal { var n: int = 0; method(string) toString() { n++; return "oie " + string(n); } }
struct Niche { place: int; chien: Chien; ami: Chien?; dir: Dir; cap: Cap; prix: Euros; }
let CARRES: int[3] = [0, 1, 4];
let GRILLE: string[2][2] = [["a", "b\n\"\\"], ["$x \${y}", "é\u{1B}"]];
let TITRE = "carrés ${CARRES} ${GRILLE} ${Dir.Nord} ${Forme.Vide}";
let LETTRES: char[3] = ['a', '\'', '"'];
let L = "${LETTRES}" + string(CARRES);
let CODES: char[4] = ['\u{7F}', '\0', '$', '\u{1F}'];
let CODES_TEXTE = "${CODES}";
struct Ferme { chien: Muet; clic: () => int; method(string) toString() { return "ferme"; } }   // son texte ne montre pas ses champs
class Muet {}
enum Sac { Vide, Contient(d: Sac[string]) }
method(Liste) liste(n: int) { var l = Liste.Fin; for (let i in 1..n) { l = Liste.Suite(i, l); } return l; }
method main() {
    let p = Point { x: 1, y: -2 };
    println(p);
    println("${p} et ${p}!");
    println("p = " + string(p));
    printf(p);
    println();
    println(Joueur { nom: "Zo\u{e9} \"x\"\n\\ \${a} $b \u{1}", c: '\'', b: true, d: 1, f: 0.1 });
    println(Rien { });
    println(Compte { nom: "a" });
    println(Secret { });
    println("${Dir.Nord} ${Cap.Est} ${Forme.Vide} ${Forme.Rond(2)} ${Forme.Carre(p, null)} ${Forme.Carre(p, "x")}");
    println(liste(4));
    println(string(liste(300000)).length);
    println(Chaine.Maillon("a", Chaine.Maillon("b", null)));
    println(Chaine.Maillon("a", Chaine.Bout));
    println(Arbre.Branche(Arbre.Feuille, 1, Arbre.Branche(Arbre.Feuille, 2, Arbre.Feuille)));
    let fils: Noeud[] = [];
    let n = Noeud.N(1, fils);
    println(n);
    fils.push(Noeud.N(2, []));
    println(n);
    fils.push(n);
    println(n);
    println(fils);
    fils.pop();
    let rex = Chien { nom: "Rex" }; let max = Chien { nom: "Max" };
    println(rex);
    println(Niche { place: 1, chien: rex, dir: Dir.Sud, cap: Cap.Ouest, prix: Euros { n: 3 } });
    println([rex, max]);
    println(["é\t", ""]);
    println([1, 2, 3]);
    println([1.0, 2.5]);
    println(['a', '"', '\'']);
    let vide: int[] = [];
    println(vide);
    println([Euros { n: 1 }]);
    let peut: int?[] = [1, null];
    println(peut);
    println(["Zoé": 12, "Luc": 9]);
    let d: string[Point] = [];
    println(d);
    d[p] = "a";
    println(d);
    println([Dir.Nord: [1, 2]]);
    println(['a': true, 'b': false]);
    println([[1, 2], [], [3]]);
    println(CARRES);
    println(GRILLE);
    println(TITRE);
    println(L);
    println(string(CARRES) == "[0, 1, 4]");
    let a: Animal = Chat { };
    let b: Bavard = Coq { };
    let c: Bavard = Chat { };
    println("${a} ${b} ${c} ${Coq { }} ${Chat { }}");
    let o = Oie { };
    println("${o} ${o.n} ${o}");
    let as: Animal[] = [o, o, a];
    println(as);
    println(["a\rb"]);
    var longue = Chaine.Maillon("fin", null);
    for (let i in 1..400000) { longue = Chaine.Maillon("m", longue); }
    println("${longue}".length);
    println(CODES_TEXTE);
    println(CODES_TEXTE == "${CODES}");
    println([Ferme { chien: Muet { }, clic: () => 1 }]);
    let ages = ["a": 1, "b": 2, "c": 3];
    ages.remove("a");
    println(ages);
    ages.remove("c");
    println(ages);
    let sac: Sac[string] = [];
    sac["vide"] = Sac.Vide;
    sac["lui"] = Sac.Contient(sac);
    println(sac);
    println(Sac.Contient(sac));
    sac.remove("lui");
}
