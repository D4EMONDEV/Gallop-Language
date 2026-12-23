enum Direction { Nord, Sud, Est, Ouest }
enum Épée { Bois, int32_t, Légendaire, }
enum Seul { Unique }

struct Pas { d: Direction; distance: int = 1; suite: Direction?; }
struct Etiquette { nom: string; forme: Forme; }

enum Forme {
    Point,
    Cercle(rayon: double),
    Rectangle(largeur: double, hauteur: double),
    Groupe(formes: Forme[], nom: string),
    Marquee(e: Etiquette, note: int?),
}

enum Arbre { Feuille, Noeud(gauche: Arbre, valeur: int, droite: Arbre) }
enum Liste { Vide, Suite(tete: int, reste: Liste) }

class Joueur {
    let nom: string;
    var regard: Direction = Direction.Sud;
    var objet: Evenement?;
    constructor(nom: string) { this.nom = nom; }
}

enum Evenement { Rien, Rencontre(qui: Joueur), Texte(t: string, c: char) }

method(string) sorte(d: Direction) { return "direction"; }
method(string) sorte(f: Forme) { return "forme"; }
method(string) sorte(n: int) { return "int"; }

method(double) aire(f: Forme) {
    return match (f) {
        Point => 0.0;
        Cercle(r) => 3.0 * r * r;
        Rectangle(l, h) => l * h;
        Groupe(formes, _) => total(formes);
        Marquee(e, _) => aire(e.forme);
    };
}

method(double) total(formes: Forme[]) {
    var t = 0.0;
    for (let f in formes) { t += aire(f); }
    return t;
}

method(Arbre) insere(a: Arbre, x: int) {
    match (a) {
        Feuille => return Arbre.Noeud(Arbre.Feuille, x, Arbre.Feuille);
        Noeud(g, v, d) => {
            if (x < v) { return Arbre.Noeud(insere(g, x), v, d); }
            return Arbre.Noeud(g, v, insere(d, x));
        }
    }
}

method(string) texte(a: Arbre) {
    return match (a) {
        Feuille => "";
        Noeud(g, v, d) => texte(g) + "${v} " + texte(d);
    };
}

method(Arbre) gauche(a: Arbre) {
    match (a) { Noeud(g, _, _) => return g; Feuille => return a; }
}

method main() {
    // Sans données : comparables, affichables, copiés.
    var d = Direction.Nord;
    let e = d;
    d = Direction.Ouest;
    println("${d} ${e} ${d == Direction.Ouest} ${d != e} ${string(e)} ${Épée.Légendaire} ${Épée.int32_t} ${Seul.Unique}");
    println(d);
    println("${sorte(d)} ${sorte(Forme.Point)} ${sorte(3)}");

    let tours = [Direction.Est, d, Direction.Sud];
    tours.push(Direction.Nord);
    for (let t in tours) { printf("${t} "); }
    println("${tours.length}");

    // Dans une struct, une classe, un T?.
    var p = Pas { d: Direction.Est };
    println("${p.d} ${p.distance} ${p.suite == null}");
    p.suite = p.d;
    p.d = Direction.Nord;
    println("${p.d} ${p.suite!} ${p.suite! == Direction.Est}");
    var peut: Direction? = null;
    println("${peut == null}");
    peut = Direction.Sud;
    println("${peut} ${peut == Direction.Sud}");

    // Avec données.
    let carre = Forme.Rectangle(2, 2.5);
    let g = Forme.Groupe([carre, Forme.Cercle(1), Forme.Point], "gr" + "oupe");
    let m = Forme.Marquee(Etiquette { nom: "é" + "t", forme: g }, null);
    println("${aire(carre)} ${aire(g)} ${aire(m)} ${total([g, m])}");
    match (m) {
        Marquee(et, note) => {
            println("${et.nom} ${note == null}");
            match (et.forme) {
                Groupe(fs, nom) => { fs.push(Forme.Cercle(2)); println("${nom} ${fs.length}"); }
                else => println("?");
            }
        }
        else => println("?");
    }
    println("${aire(g)}");

    // Récursif.
    var a = Arbre.Feuille;
    for (let x in [5, 2, 8, 1, 3, 9]) { a = insere(a, x); }
    println("${texte(a)}| ${texte(gauche(a))}| [${texte(gauche(Arbre.Feuille))}]");
    var l = Liste.Vide;
    for (var i = 0; i < 300000; i++) { l = Liste.Suite(i, l); }
    var n = 0;
    var fini = false;
    while (!fini) {
        match (l) { Suite(t, r) => { n += t % 2; l = r; } Vide => fini = true; }
    }
    println("${n}");

    // Objets partagés à travers un cas.
    let j = Joueur("Zelda" + "");
    let ev = Evenement.Rencontre(j);
    match (ev) { Rencontre(q) => q.regard = Direction.Ouest; else => {} }
    println("${j.regard} ${j.objet == null}");
    j.objet = Evenement.Texte("a" + "b", 'é');
    let o = j.objet;
    if (o != null) {
        println(match (o) { Texte(t, c) => t + c; Rien => "rien"; Rencontre(q) => q.nom; });
    }
    j.objet = Evenement.Rien;
    println("${j.objet == null}");
}
