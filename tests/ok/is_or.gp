// x is A or B : l'un de ces motifs. Les mêmes que dans un « match », sans rien nommer.
enum Dir { Nord, Sud, Est, Ouest }
enum Forme { Rond(r: int), Carre(c: int), Vide }
interface Bête { method(string) nom(); }
class Chien implements Bête { method(string) nom() { return "chien"; } }
class Chat implements Bête { method(string) nom() { return "chat"; } }
class Loup implements Bête { method(string) nom() { return "loup"; } }
let SAUT = '\n';
let WEEKEND = "dimanche";

class Compteur { static var appels: int = 0; }
method(char) suivant(t: string) { Compteur.appels++; return t[Compteur.appels % t.length]; }
method(bool) estBlanc(c: char) { return c is ' ' or '\t' or SAUT; }
method(bool) estLettre(c: char) { return c is 'a'..'z' or 'A'..'Z' or 'é' or '_'; }
method(bool) vertical(d: Dir) { return d is Nord or Sud; }
method(string) texte(n: int) { return "t${n}"; }
method(int) compte(n: int?) { if (n is null or 0) { return -1; } return n + 1; }

method main() {
    println("${estBlanc(' ')} ${estBlanc('\t')} ${estBlanc('\n')} ${estBlanc('x')}");
    println("été_Bon 3-x".filter(c => estLettre(c)));
    println("  a \t b ".filter(c => !(c is ' ' or '\t')));
    println([Dir.Nord, Dir.Est, Dir.Sud, Dir.Ouest].map(d => vertical(d)));
    for (let j in ["samedi", "lundi", "dimanche"]) { println("${j} : ${j is "samedi" or WEEKEND}"); }
    for (let n in [-3, 0, 5, 9, 10, 20, 21]) { printf("${n is 1..9 or 20 or -3} "); }
    println("");
    let formes = [Forme.Rond(3), Forme.Carre(2), Forme.Vide];
    println(formes.map(f => f is Rond or Vide));
    let bêtes: Bête[] = [Chien { }, Chat { }, Loup { }];
    println(bêtes.filter(b => b is Chien or Loup).map(b => b.nom()));
    println("${compte(null)} ${compte(0)} ${compte(4)}");
    // La valeur n'est calculée qu'une fois.
    if (suivant("abc") is 'x' or 'y' or 'b') { println("un seul appel : ${Compteur.appels}"); }
    if (!(texte(2) is "t1" or "t3")) { println("ni l'un ni l'autre"); }
    println(if (texte(3) is "t1" or "t3" && Compteur.appels is 1 or 2) "les deux" else "non");
    let is = 3; let or = 4;         // ailleurs, ce sont des noms comme les autres
    println("${is + or} ${or is 3 or 4} ${is == or || or is 4}");
    var i = 0;
    let t = "a, b; c";
    while (i < t.length && !(t[i] is ';' or '!')) { i++; }
    println(i);
    var voyelles = 0;
    for (let c in "les roues du vieux camion") { if (c is 'a' or 'e' or 'i' or 'o' or 'u' or 'y') { voyelles++; } }
    println(voyelles);
    let d: Dir? = null;
    println("${d is Nord or Sud} ${d is Nord or null} ${true is true or false}");
}

test "dans un test" { check('a' is 'a' or 'b'); }
