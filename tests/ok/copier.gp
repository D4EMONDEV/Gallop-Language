// objet with { champ: valeur } : une copie, où ces champs ont une autre valeur.

struct Point {
    x: int;
    y: int;
    nom: string?;
    method(Point) plusHaut() { return this with { y: y + 1 }; }
    method monte() { let avant = this with { }; y += 10; println("  ${avant.y} puis ${y}"); }
}

struct Segment { a: Point; b: Point; }

class Operation {
    let jour: int;
    var libelle: string;
    var montant: double = 0.0;
    var notes: string[] = [];
    var suite: Operation? = null;
    weak var liee: Operation? = null;
    var action: (() => string)? = null;
    private var cachee: int = 7;
    method cache(n: int) { cachee = n; }
    method(string) texte() { return "${jour} ${libelle} ${montant} ${notes} ${cachee}"; }
    method(Operation) secrete() { return this with { cachee: cachee * 2, jour: 0 }; }
}

class Forme {
    let nom: string;
    var couleur: string = "noir";
    method(string) decris() { return "${nom} ${couleur}"; }
}

class Cercle extends Forme {
    let rayon: double;
    var centre: Point = Point { x: 0, y: 0, nom: "o" };
    override method(string) decris() { return "${super.decris()} de rayon ${rayon} en ${centre}"; }
}

class Rond extends Cercle { let creux: bool = false; override method(string) decris() { return "${super.decris()} ${creux}"; } }

class Fraction {
    let haut: int;
    let bas: int;
    var note: string? = null;
    constructor(haut: int, bas: int) { this.haut = haut; this.bas = bas; }
    method(Fraction) inverse() { return this with { haut: bas, bas: haut }; }
}

class Boite<T> {
    var valeur: T;
    var tours: int = 0;
    method(Boite<T>) remplie(v: T) { return this with { valeur: v, tours: tours + 1 }; }
}

exception Rate { message: string; code: int; }
class Vide { }

method(string) rate(n: int) { if (n > 1) { throw Rate { message: "raté", code: n }; } return "bon ${n}"; }

method structs() {
    println("struct");
    let p = Point { x: 1, y: 2 };
    let q = p with { x: 0, y: p.y + 1 };
    println("  ${p} ${q} ${q.plusHaut()} ${(p with { nom: "p" }).nom!}");
    println("  ${p with { x: 5 } with { y: 6, nom: "deux fois" }} ${p with { } == p}");
    let s = Segment { a: p, b: q with { nom: "b" } };
    println("  ${s with { a: s.a with { x: 9 } }}");
    println("  ${s}");
    var m = p;
    m.monte();
    m = m with { y: 0 };
    println("  ${m} ${p}");
    let e = Rate { message: "a", code: 1 } with { code: 2 };
    println("  ${e.message} ${e.code}");
}

method objets() {
    println("objets");
    let a = Operation { jour: 3, libelle: "Loyer", montant: 650.5 };
    a.liee = a;
    a.cache(1);
    a.action = () => "action";
    let b = a with { jour: 4, montant: 7 };
    println("  ${a.texte()} / ${b.texte()} / ${b.secrete().texte()}");
    b.libelle = "Autre";
    b.notes.push("partagée");           // la copie contient le même tableau
    println("  ${a.libelle} ${a.notes} ${a == b} ${b.liee == a} ${b.action!()}");
    let c = a with { notes: a.notes.copy(), suite: b, libelle: a.libelle + " bis", liee: b, action: null };
    c.notes.push("à elle");
    println("  ${a.notes} ${c.notes} ${c.suite!.libelle} ${c.liee == b} ${c.action == null}");
    println("  ${(a with { }).texte()}");
    let vide = Vide { };
    println("  ${vide == vide with { }}");
    let f = Fraction(1, 2);
    let g = f.inverse() with { note: "inversée" };
    println("  ${g.haut}/${g.bas} ${g.note!} ${f.note == null}");
    let boite = Boite<string> { valeur: "a" }.remplie("b").remplie("c");
    println("  ${boite.valeur} ${boite.tours} ${(Boite { valeur: 1.5 } with { valeur: 2 }).valeur}");
}

method familles() {
    println("familles");
    let formes: Forme[] = [Forme { nom: "carré" }, Cercle { nom: "cercle", rayon: 2.5 }, Rond { nom: "rond", rayon: 1.0, creux: true }];
    for (let f in formes) {
        let autre = f with { couleur: "rouge" };        // un Cercle reste un Cercle
        println("  ${autre.decris()} / ${f.decris()}");
    }
    let c = Cercle { nom: "c", rayon: 1.0 };
    println("  ${(c with { rayon: 3.0, nom: "d", centre: c.centre with { x: 4 } }).decris()}");
}

method(Operation) seulRisque(o: Operation, n: int) { return o with { libelle: rate(n) }; }     // l'erreur ne vient que de la nouvelle valeur

method erreurs() {
    println("erreurs");
    for (let n in 1..3) { try { println("  ${seulRisque(Operation { jour: n, libelle: "x" }, n).libelle}"); } catch (e: Rate) { println("  ${e.message}"); } }
    let a = Operation { jour: 1, libelle: "a" };
    for (let i in 1..3) {
        try { println("  ${(a with { libelle: rate(i), notes: [rate(i)] }).texte()}"); } catch (e: Rate) { println("  ${e.message} ${e.code}"); }
    }
    // La copie se fait d'abord, puis les valeurs dans l'ordre où elles sont écrites.
    let change = (texte: string) => { a.libelle = texte; return texte.length; };
    println("  ${(a with { jour: change("changé"), montant: change("encore") }).texte()} ${a.libelle}");
}

method main() {
    structs();
    objets();
    familles();
    erreurs();
    // « with » reste un nom comme un autre.
    let with = Point { x: 1, y: 1, nom: "with" };
    println("${with with { x: 2 }} ${with.x}");
    let jour = date(2024, 1, 31) with { hour: 8 };
    println("${jour} ${jour.weekday}");
    println("${jour with { day: 1 }} ${(jour with { day: 1 }).weekday} ${jour with { month: 2 }}");
}
