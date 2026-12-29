struct Point {
    x: int;
    y: int = 0;

    method(int) somme() { return x + y; }
    method avance(dx: int) { x += dx; }
    method(int) indirect() { avance(1); return 0; }
    method(int) loin() { return if (x > 0) indirect() else somme(); }
    method avance() { somme(); }
    method deux(a: int, b: int) { this.y = a + b; }
    method(int) y() { return 1; } //! « Point » a déjà un champ « y ».
    method remplace(p: Point) { this = p; } //! « this » ne se remplace pas. Solution : change ses champs.
}

struct Segment {
    a: Point;
    noms: string[] = [];

    method(() => int) lecture() { return () => a.x; }
    method(() => int) ecriture() {
        a.avance(1);
        return () => a.x + noms.length + a.y; //! Cette fonction n'aurait qu'une copie de « this », que « ecriture » modifie. Solution : copie toi-même ce dont elle a besoin, « let copie = this; ».
    }
    method dedans() { let f = () => { a.x = 3; }; f(); } //! Cette fonction n'aurait qu'une copie de « this », que « dedans » modifie. Solution : copie toi-même ce dont elle a besoin, « let copie = this; ».
    method nom() { let f = bouge; f(); } //! Cette fonction n'aurait qu'une copie de « this », que « nom » modifie. Solution : copie toi-même ce dont elle a besoin, « let copie = this; ».
    method bouge() { a.indirect(); }
    method(bool) liste() { a.x = 1; return noms.any(n => n.length == a.x); } // écrit dans une boucle, sans copie
}

class Boite {
    var libre: Point = Point { x: 1 };
    let fixe: Point = Point { x: 2 };
    var suivante: Boite?;
    let debut: int = Point { x: 1 }.indirect(); //! « indirect » modifie la struct, mais cette valeur est une copie, qui disparaît aussitôt. Solution : range-la d'abord dans une « var ».

    method agit() {
        libre.avance(1);
        fixe.avance(1); //! « avance » modifie la struct, mais le champ « fixe » est déclaré avec « let ».
        this.fixe.somme();
    }
}

enum Forme { Disque(centre: Point), Rien }

method(Point) cree() { return Point { x: 1 }; }

method essai(p: Point, forme: Forme) {
    p.somme();
    p.avance();
    p.avance(1); //! « avance » modifie la struct, mais « p » est un paramètre : tu ne peux pas le changer. Solution : copie-le dans une « var ».
    let fixe = p;
    fixe.loin(); //! « loin » modifie la struct, mais « fixe » est déclaré avec « let ». Solution : déclare-le avec « var ».
    println(fixe.somme());
    cree().avance(2); //! « avance » modifie la struct, mais cette valeur est une copie, qui disparaît aussitôt. Solution : range-la d'abord dans une « var ».
    println(cree().somme());
    match (forme) {
        Disque(centre) => centre.avance(1); //! « avance » modifie la struct, mais « centre » vient d'un cas : tu ne peux pas la changer.
        Rien => {}
    }
}
