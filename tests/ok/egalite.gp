// « == » entre struct, enums avec données et tableaux de taille fixe : champ par champ.
class Chien { let nom: string; }
enum Dir { Nord, Sud }
struct Point {
    x: int;
    y: int;
    method(bool) origine() { return this == Point { x: 0, y: 0 }; }
}
struct Rien {}
struct Tout {
    entier: int; reel: double; court: float; vrai: bool; lettre: char; texte: string; dir: Dir; chien: Chien;
    point: Point; grille: int[2][2]; points: Point[2]; peut: int?; peutTexte: string?; peutPoint: Point?; peutChien: Chien?; peutDir: Dir?;
}

method(Tout) modele(chien: Chien, texte: string) {
    return Tout {
        entier: 1, reel: 1.5, court: 2.5, vrai: true, lettre: 'é', texte: texte, dir: Dir.Sud, chien: chien,
        point: Point { x: 1, y: 2 }, grille: [[1, 2], [3, 4]], points: [Point { x: 1, y: 1 }, Point { x: 2, y: 2 }],
        peut: 7, peutTexte: texte, peutPoint: Point { x: 3, y: 3 }, peutChien: chien, peutDir: Dir.Nord
    };
}

method struct_() {
    let a = Point { x: 1, y: 2 };
    var b = a;
    println("${a == b} ${a != b} ${Rien { } == Rien { }} ${a.origine()} ${Point { x: 0, y: 0 }.origine()}");
    b.y++;
    println("${a == b} ${a != b} ${b == Point { x: 1, y: 3 }}");
}

// Un seul champ différent suffit, quel qu'il soit.
method champs() {
    let rex = Chien { nom: "Rex" };
    let a = modele(rex, "a" + "bc");
    let b = modele(rex, "ab" + "c");
    println("${a == b} ${b == a} ${a != b}");
    var essais: Tout[] = [];
    for (let i in 0..<20) { essais.push(b); }
    essais[0].entier = 2; essais[1].reel = 1.25; essais[2].court = 2; essais[3].vrai = false; essais[4].lettre = 'e';
    essais[5].texte = "abd"; essais[6].dir = Dir.Nord; essais[7].chien = Chien { nom: "Rex" }; essais[8].point.y = 0;
    essais[9].grille[1][1] = 0; essais[10].points[1].x = 0; essais[11].peut = 0; essais[12].peut = null; essais[13].peutTexte = "x";
    essais[14].peutTexte = null; essais[15].peutPoint = null; essais[16].peutPoint = a.point; essais[17].peutChien = null;
    essais[18].peutDir = null; essais[19].peutDir = Dir.Sud;
    println("${essais.any(e => e == a)} ${essais.all(e => a != e)} ${essais.length}");
    var c = a; var d = a;
    c.peut = null; d.peut = null; c.peutTexte = null; d.peutTexte = null; c.peutPoint = null; d.peutPoint = null; c.peutChien = null; d.peutChien = null;
    println("${c == d} ${c == a} ${a == c}");       // deux null sont égaux
}

enum Forme { Vide, Rien, Rond(r: double), Carre(p: Point, nom: string), Double(a: Forme, b: Forme) }
enum Liste { Fin, Suite(reste: Liste, valeur: int) }
enum Mesure { Aucune, Prise(d: double?) }
enum Chaine { Maillon(reste: Chaine?, mot: string), Bout }

method(Liste) liste(n: int, dernier: int) {
    var l = Liste.Suite(Liste.Fin, dernier);
    for (let i in 1..n) { l = Liste.Suite(l, i); }
    return l;
}

method(Chaine) chaine(n: int, premier: string) {
    var c = Chaine.Maillon(null, premier);
    for (let i in 1..n) { c = Chaine.Maillon(c, "m"); }
    return c;
}

method enums() {
    let r = Forme.Rond(2);
    println("${r == Forme.Rond(2.0)} ${r == Forme.Rond(3)} ${r == Forme.Vide} ${Forme.Vide == Forme.Vide} ${Forme.Vide == Forme.Rien} ${Forme.Vide != r}");
    let p = Point { x: 1, y: 2 };
    println("${Forme.Carre(p, "a" + "b") == Forme.Carre(p, "ab")} ${Forme.Carre(p, "ab") == Forme.Carre(p, "ac")}");
    println("${Forme.Double(r, r) == Forme.Double(Forme.Rond(2), Forme.Rond(2))} ${Forme.Double(r, r) == Forme.Double(r, Forme.Vide)} ${Forme.Double(Forme.Vide, r) == Forme.Double(r, r)}");
    println("${liste(500000, 1) == liste(500000, 1)} ${liste(500000, 1) == liste(500000, 2)} ${liste(2, 1) == liste(3, 1)}");
    let a = Chaine.Maillon(Chaine.Maillon(null, "y" + ""), "x");
    println("${a == Chaine.Maillon(Chaine.Maillon(null, "y"), "x")} ${a == Chaine.Maillon(null, "x")} ${a == Chaine.Maillon(Chaine.Maillon(Chaine.Bout, "y"), "x")} ${Chaine.Maillon(null, "x") == a}");
    println("${chaine(500000, "a") == chaine(500000, "a")} ${chaine(500000, "a") == chaine(500000, "b")}");
    let nan = 0.0 / (p.x - 1);
    let n = Forme.Rond(nan);
    println("${n == n} ${n != n} ${Forme.Double(n, r) == Forme.Double(n, r)}");   // nan est différent de lui-même
    let m = Mesure.Prise(nan);
    println("${m == m} ${Mesure.Prise(null) == Mesure.Prise(null)} ${Mesure.Prise(1) == Mesure.Prise(1)}");
}

let CARRES: int[3] = [0, 1, 4];
let GRILLE: string[2][2] = [["a", "b"], ["c", "d"]];
let DECIMAUX: double[2] = [0.5, 1];
let MEMES = CARRES == [0, 1, 4];
let AUTRES = CARRES != [0, 1, 5];
let GRILLES = GRILLE == [["a", "b"], ["c", "x"]];
let REELS = DECIMAUX == [0.5, 1.0];
let PROCHES = DECIMAUX == [0.5, 1.01];

method fixes() {
    println("${MEMES} ${AUTRES} ${GRILLES} ${REELS} ${PROCHES}");
    let a: int[3] = [1, 2, 3];
    var b = a;
    println("${a == b} ${a == [1, 2, 3]} ${[1, 2, 3] == a} ${[0; 3] == a} ${a != [1, 2, 4]}");
    b[2] = 0;
    println("${a == b} ${a == (if (b[2] == 0) [1, 2, 3] else [0; 3])} ${CARRES == [0, 1, 4]}");
    let c: float[2] = [0.5, 1];
    println("${c == [0.5, 1]} ${GRILLE == [["a", "b"], ["c", "d"]]}");
}

method recherche() {
    let t = [Point { x: 1, y: 1 }, Point { x: 2, y: 2 }, Point { x: 1, y: 1 }];
    println("${t.contains(Point { x: 2, y: 2 })} ${t.contains(Point { x: 2, y: 1 })} ${t.indexOf(t[2]) ?? -1} ${t.indexOf(Point { x: 9, y: 9 }) ?? -1}");
    println("${[Forme.Vide, Forme.Rond(1)].indexOf(Forme.Rond(1)) ?? -1} ${[CARRES].contains([0, 1, 4])}");
    let fixe: Point[2] = [t[0], t[1]];
    println(fixe.indexOf(Point { x: 2, y: 2 }) ?? -1);
}

// Chaque côté est calculé une fois, de gauche à droite ; ce que l'un change ne modifie pas ce que l'autre a déjà lu.
class Boite {
    var p: Point = Point { x: 0, y: 0 };
    var nom: Mot = Mot { t: "a" + "b" };
    method(Point) avance() { println("avance"); p.x++; return p; }
    method(Mot) change() { nom = Mot { t: "c" + "d" }; return nom; }
}
struct Mot { t: string; }
method ordre() {
    let b = Boite { };
    println(b.p == b.avance());
    println(b.avance() == b.p);
    println(b.nom == b.change());
    println(b.change() == Mot { t: "c" + "d" });
    var p = Point { x: 1, y: 1 };
    let bouge = () => { p.x = 5; return p; };
    println(p == bouge());
    println(p == bouge());
}

method main() {
    struct_();
    champs();
    enums();
    fixes();
    recherche();
    ordre();
}
