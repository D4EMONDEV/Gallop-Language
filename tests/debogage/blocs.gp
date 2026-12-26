struct Point { x: int; y: double; }
struct Trait { a: Point; b: Point; nom: string; }
enum Forme { Rien, Rond(centre: Point, rayon: double), Mot(texte: string) }
exception Panne { quoi: string; }
class Noeud {
    let nom: string;
    var suivant: Noeud?;
    weak var avant: Noeud?;
}
class Compte {
    static var ouverts: int = 0;
    let titre: string;
    var solde: double = 0;
    constructor(titre: string) { this.titre = titre; Compte.ouverts++; }
    method verser(n: double) {
        if (n < 0) { throw Panne { quoi: "négatif" }; }
        solde += n;
    }
}
method(Trait) tracer(a: Point, n: int) {
    let b = Point { x: a.x + n, y: a.y * 2 };
    return Trait { a: a, b: b, nom: "t${n}" };
}
method(T) premier<T>(t: T[]) {
    let x = t[0];
    return x;
}
method main() {
    let tr = tracer(Point { x: 1, y: 2.5 }, 4);
    var grille: int[3] = [7, 8, 9];
    var total = 0;
    let ajoute = (n: int) => { total += n; };
    for (let i, g in grille) { ajoute(g * i); }
    let formes = [Forme.Rien, Forme.Rond(Point { x: 5, y: 6 }, 1.5), Forme.Mot("été")];
    for (let f in formes) {
        match (f) {
            Rond(c, r) => { println("${c.x} ${r}"); }
            Mot(t) => { println(t); }
            else => { println("rien"); }
        }
    }
    let n = Noeud { nom: "a", suivant: Noeud { nom: "b" } };
    let vide: string? = null;
    let c = Compte("livret");
    try { c.verser(12.5); c.verser(-1); }
    catch (e: Panne) { println("panne ${e.quoi} ${vide == null}"); }
    let p = premier(["un", "deux"]);
    for (let k in 1..2) {
        let carre = k * k;
        println("${carre} ${p} ${tr.nom} ${n.nom} ${total}");
    }
}
