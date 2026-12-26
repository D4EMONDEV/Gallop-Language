// Un nom précédé de l'import dont il vient : cartes.Point.
import noms_precis.cartes;
import noms_precis.outils.dessin;

class Loup extends cartes.Chien implements cartes.Bruit {
    constructor() { super("Loup"); }
    method(string) bruit() { return "hou"; }
}

let COTE = cartes.TAILLE + dessin.TAILLE;

method(string) nomme(c: cartes.Couleur) {
    return match (c) { cartes.Couleur.Rouge => "rouge"; Noir => "noir"; cartes.Couleur.Autre(n) => "autre ${n}"; };
}

method lance() { throw cartes.Raté { pourquoi: "exprès" }; }

method main() {
    let a = cartes.Point { x: 1, y: 2 };
    let b: dessin.Point = dessin.Point { x: 3, y: 4 };
    let c: noms_precis.outils.dessin.Point[] = [b, noms_precis.outils.dessin.Point { x: 5, y: 6 }];
    println("${a} ${b} ${c.length} ${c[1]}");
    println("${cartes.trace(1)} ${dessin.trace(1)} ${noms_precis.outils.dessin.trace(2)} ${somme(1, 2)} ${cartes.somme(3, 4)}");
    println("${cartes.TAILLE} ${dessin.TAILLE} ${COTE} ${cartes.Compteur.MAX}");
    cartes.Compteur.total = 4;
    cartes.Compteur.total++;
    println(cartes.Compteur.total);
    let g: int[cartes.TAILLE] = [1, 2, 3];
    let grille: int[dessin.TAILLE][cartes.Compteur.MAX] = [[0; 9]; 4];
    println("${g} ${grille.length} ${grille[0].length}");
    let p = cartes.Pile<int> { };
    p.push(3);
    let q = cartes.Pile<cartes.Point>.vide();
    q.push(a);
    let r: cartes.Pile<dessin.Point>? = null;
    println("${p.t} ${q.t[0]} ${r == null}");
    println("${nomme(cartes.Couleur.Rouge)} ${nomme(cartes.Couleur.Autre(4))}");
    let animal: cartes.Animal = Loup();
    println(match (animal) { cartes.Chien(d) => "chien ${d.nom} ${d.crie()}"; else => "?"; });
    try { lance(); } catch (e: cartes.Raté) { println(e.pourquoi); }
    println([1, 2].map(cartes.trace));
    let f: (int) => int = dessin.trace;
    println(f(5));
    println(match (g[2]) { cartes.TAILLE => "trois"; dessin.TAILLE => "quatre"; else => "?"; });
    println("${cartes.premier(["a"])} ${cartes.premier<int>([7])}");
    let rex = cartes.Chien("Rex");
    println(rex.crie());
    let cartes = [1, 2, 3];     // une variable du même nom passe devant
    println("${cartes.length} ${cartes[0] < cartes.length}");
}
