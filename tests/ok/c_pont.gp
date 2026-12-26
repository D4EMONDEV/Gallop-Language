// Des fonctions écrites en C, dans un fichier du programme.
extern "c_pont.c" {
    class Pile;
    struct Point { x: double; y: double = 1; }
    struct Fiche { nom: string?; age: int; ou: Point; notes: int[3]; ok: bool; lettre: char; }
    struct Case { x: int; y: int; }
    struct Trajet { nom: string[2]; points: Case[2]; piles: Pile?[2]; }
    method(Trajet) retour(t: Trajet);
    method(Case) voisine(c: Case);
    let ROUGE: int;
    let VERT: int;
    let ORIGINE: Point;
    let TITRE: string;
    method(Pile?) pile_new(n: int);
    method(int) pile_ouvre(cases: Pile?[]);
    method pile_push(p: Pile, v: int);
    method(int) pile_pop(p: Pile);
    method pile_free(p: Pile);
    method(Pile) pile_same(p: Pile);
    method(Point) milieu(a: Point, b: Point);
    method(double) norme(p: Point?);
    method(Point?) loin(n: int);
    method(Fiche) vieillir(f: Fiche);
    method(int) somme(t: int[], n: int);
    method doubler(t: double[], n: int);
    method bouger(t: Point[], n: int);
    method renommer(t: Fiche[], n: int);
    method retourner(t: Fiche[], n: int);
    method(Fiche?) aine(t: Fiche[], n: int);
    method(string?) premier_nom(a: Fiche[], b: Fiche[]);
    method pendant(t: Fiche[], f: () => void);
    method chaque(n: int, f: (int) => void);
    method(int) plier(n: int, f: (int, int) => int);
    method dire(f: ((string, Pile, Point, string?) => void)?);
    method(bool) tester(f: (Point?) => bool);
    method(string?) peut(n: int);
    method(char) lettre(c: char);
    method(float) moitie(x: float);
    struct Etat { nom: string; lien: string? = null; pile: Pile? = null; }
    method(Etat) etat(e: Etat);
    method(int) rappelle(f: (int) => int);
    method(char) code(c: int);
    method inverser(t: bool[], n: int);
    method majuscules(t: char[], n: int);
    method(int) MAX(a: int, b: int);
    method(double) MAX(a: double, b: double);
}

class Boite {
    let p: Pile = pile_new(0)!;
    static var total: int = 0;
    destructor() { pile_free(p); }
}

method compte(i: int) { Boite.total += i; }
method(int) plus(a: int, b: int) { return a + b; }
method(bool) existe(p: Point?) { return p != null && p.x == 5; }

exception Oups { n: int; }
method(int) rate(n: int) { if (n == 2) { throw Oups { n: n }; } return n; }
method(int) attrape(n: int) { try { return rate(n); } catch (e) { return 100; } }

// Une struct du C est une struct comme les autres.
method decrire(e: Etat, d: int[Case]) {
    println("${e.nom} ${e == Etat { nom: "Zoé" }} ${d[voisine(Case { x: 1, y: 1 })] ?? 0}");
}

method(Fiche) fiche(nom: string, age: int) {
    return Fiche { nom: "${nom} (${age})", age: age, ou: ORIGINE, notes: [0; 3], ok: true, lettre: 'a' };
}

class Equipe { static var fiches: Fiche[] = []; }

// Le C range, échange et renvoie des éléments dont le texte n'existe que dans le tableau.
method tableaux() {
    let t = [fiche("Zoé", 12), fiche("Max", 40), fiche("Léa", 7)];
    retourner(t, 3);
    println("${t.map(f => f.nom ?? "?")} ${aine(t, 3)!.nom ?? "?"} ${aine(t, 0) == null}");
    let autre = [fiche("Noé", 1)];
    println("${premier_nom(t, autre) ?? "?"} ${t[0].nom ?? "?"} ${autre[0].nom ?? "?"} ${premier_nom(t, t) ?? "?"}");
    Equipe.fiches.push(fiche("Ana", 3));
    pendant(Equipe.fiches, () => { Equipe.fiches[0] = fiche("remplacée", 5); Equipe.fiches.push(fiche("en plus", 6)); });
    println("${Equipe.fiches.map(f => "${f.nom ?? "?"} ${f.age}")}");
}

method main() {
    tableaux();
    println("${ROUGE} ${VERT} ${ORIGINE} ${TITRE} ${ROUGE + VERT}");
    let b = Boite { };
    pile_push(b.p, 5);
    pile_push(b.p, 8);
    println("${pile_pop(b.p)} ${pile_same(b.p) == b.p} ${pile_new(-1) == null}");
    println("${milieu(Point { x: 1, y: 2 }, Point { x: 3 })} ${norme(Point { x: 3, y: 4 })} ${norme(null)}");
    println("${loin(1)?.x ?? 0} ${loin(0) == null}");
    let f = Fiche { nom: "Zoé", age: 41, ou: Point { x: 1 }, notes: [1, 2, 3], ok: true, lettre: 'a' };
    println("${vieillir(f)}");
    println("${vieillir(Fiche { nom: "Zoé", age: 90, ou: Point { x: 1 }, notes: [1, 2, 3], ok: true, lettre: 'a' }).nom ?? "personne"}");
    let t = [1, 2, 3];
    let d = [1.5, 2];
    doubler(d, d.length);
    println("${somme(t, t.length)} ${d}");
    let points = [Point { x: 1 }, Point { x: 2 }];
    bouger(points, points.length);
    let fiches = [f, f, f];
    renommer(fiches, 3);
    println("${points} ${fiches.map(f => f.nom ?? "")}");
    chaque(5, compte);
    chaque(3, i => { Boite.total += 100; });
    println("${Boite.total} ${plier(5, plus)} ${plier(5, (a, b) => a + 2 * b)}");
    dire((s, p, q, n) => { pile_push(p, 1); println("${s} ${pile_pop(p)} ${q} ${n ?? "nul"}"); });
    dire(null);
    println("${tester(existe)} ${peut(1) ?? ""} ${peut(0) ?? "non"} ${lettre('a')} ${moitie(3)}");

    for (let nom in ["Zoé", "Chloéé", "abcdé", "p", ""]) { println("${etat(Etat { nom: nom, lien: nom }).nom}|"); }
    println("${rappelle(attrape)} ${code(0)} ${code(1)} ${code(2)}");
    let oui = [true, false];
    let mots = ['a', 'b'];
    inverser(oui, 2);
    majuscules(mots, 2);
    println("${oui} ${mots} ${MAX(3, 4)} ${MAX(1.5, 0.5)}");
    var vide: int[] = [];
    println("${somme(vide, 0)}");
    decrire(etat(Etat { nom: "Zoé" }), [Case { x: 2, y: 1 }: 7]);
    let r = retour(Trajet { nom: ["aller", "é"], points: [Case { x: 1, y: 2 }, Case { x: 3, y: 4 }], piles: [pile_new(-1), null] });
    println("${r.nom} ${r.points} ${r.piles[0] == null}");
    let cases: Pile?[] = [null, null];
    println(pile_ouvre(cases));
    let ouverte = cases[0]!;
    pile_push(ouverte, 8);
    println("${pile_pop(ouverte)} ${cases[1] == null} ${pile_ouvre(cases)} ${cases[0] == ouverte}");
    pile_free(ouverte);
    pile_free(cases[0]!);
    let choix = if (ROUGE > 5) pile_new(0) else null;
    if (choix != null) { pile_push(choix, 3); println("${pile_pop(choix)}"); pile_free(choix); }
}
