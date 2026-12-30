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
    let f = p.avance; //! « avance » modifie la struct : désignée ainsi, elle n'en modifierait qu'une copie. Solution : écris « () => valeur.avance() ».
    appelle(p.pousse); //! « pousse » modifie la struct : désignée ainsi, elle n'en modifierait qu'une copie. Solution : écris « x => valeur.pousse(x) ».
    let d: (int, int) => void = p.deux; //! « deux » modifie la struct : désignée ainsi, elle n'en modifierait qu'une copie. Solution : écris « (x, y) => valeur.deux(x, y) ».
    println([1].map(p.pousse).length); //! Cet appel ne renvoie aucune valeur. | « pousse » modifie la struct : désignée ainsi, elle n'en modifierait qu'une copie. Solution : écris « x => valeur.pousse(x) ».
    appelle(x => p.pousse(x));

    let points = [p];
    for (let q in points) { q.avance(); } //! « avance » modifie la struct, mais « q » est une copie de l'élément. Solution : écris « for (let i, q in points) », puis « points[i].avance() ».
    points[0].avance();
    let dico = ["a": p];
    dico["a"]!.avance(); //! « avance » modifie la struct, mais « ! » donne ici une copie. Solution : range-la dans une « var », change-la, puis remets-la à sa place.
    dico["a"].avance(); //! Cette valeur, de type « Point? », est peut-être null. Solution : teste-la en la nommant, « if (let x = ...) », ou utilise « ?. », « ?? » ou « ! ».
    points.pop().avance(); //! « avance » modifie la struct, mais cette valeur est une copie, qui disparaît aussitôt. Solution : range-la d'abord dans une « var ».

    let b = Boite { s: Segment { a: p }, t: Segment { a: p } };
    b.t.a.avance();
    b.s.a.avance(); //! « avance » modifie la struct, mais le champ « s » est déclaré avec « let ».
    let g = () => b.s.a.avance(); //! « avance » modifie la struct, mais le champ « s » est déclaré avec « let ».
    b.t.b!.avance(); //! « avance » modifie la struct, mais « ! » donne ici une copie. Solution : range-la dans une « var », change-la, puis remets-la à sa place.
    (if (p.x > 0) p else p).avance(); //! « avance » modifie la struct, mais cette valeur est une copie, qui disparaît aussitôt. Solution : range-la d'abord dans une « var ».
    var peut = dico["a"];
    peut.avance(); //! « peut », de type « Point? », est peut-être null. Solution : teste-le d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    if (peut != null) { peut.avance(); }
    p.recule(); //! « Point » n'a pas de méthode « recule ».
    p.avance(1, 2); //! « avance() » n'attend aucun argument, et tu en donnes 2.
}
