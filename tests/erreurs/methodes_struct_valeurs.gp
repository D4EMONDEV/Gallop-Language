struct Point {
    x: int;
    method(int) somme() { return x; }
    method(int) avance() { x++; return x; }
    method pousse(dx: int) { x += dx; }
    method deux(a: int, b: int) { x = a + b; }
}

struct Segment { a: Point; b: Point?; }

class Boite { let s: Segment; var t: Segment; }

method appelle(f: (int) => void) { f(1); }

method main() {
    var p = Point { x: 1 };
    let lit = p.somme;
    let f = p.avance; //! « avance » modifie la struct : désignée ainsi, elle n'en modifierait qu'une copie ; écrivez () => valeur.avance()
    appelle(p.pousse); //! écrivez x => valeur.pousse(x)
    let d: (int, int) => void = p.deux; //! écrivez (x, y) => valeur.deux(x, y)
    println([1].map(p.pousse).length); //! cet appel ne renvoie aucune valeur | écrivez x => valeur.pousse(x)
    appelle(x => p.pousse(x));

    let points = [p];
    for (let q in points) { q.avance(); } //! « avance » modifie la struct, mais « q » est déclarée avec « let »
    points[0].avance();
    let dico = ["a": p];
    dico["a"]!.avance(); //! « ! » donne ici une copie ; rangez-la dans une « var », modifiez-la, puis réaffectez-la
    dico["a"].avance(); //! peut être null
    points.pop().avance(); //! cette valeur est une copie temporaire

    let b = Boite { s: Segment { a: p }, t: Segment { a: p } };
    b.t.a.avance();
    b.s.a.avance(); //! le champ « s » est déclaré avec « let »
    let g = () => b.s.a.avance(); //! le champ « s » est déclaré avec « let »
    b.t.b!.avance(); //! « ! » donne ici une copie
    (if (p.x > 0) p else p).avance(); //! cette valeur est une copie temporaire
    var peut = dico["a"];
    peut.avance(); //! peut être null
    if (peut != null) { peut.avance(); }
    p.recule(); //! « Point » n'a pas de méthode « recule »
    p.avance(1, 2); //! attend 0 argument
}
