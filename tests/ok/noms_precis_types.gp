// Un nom précisé partout où un type, une méthode ou une valeur s'écrit.
import noms_precis.cartes;
import noms_precis.outils.dessin;

class Coffre<T> { let x: T; }
struct Clé { n: int; }
class Bavard implements cartes.Bruit { method(string) bruit() { return "bla"; } }
class Garde {
    weak var p: cartes.Point? = null;
    static let N: int = cartes.TAILLE * 2;
    let f: (cartes.Point) => int = p => p.x;
    var e: cartes.Couleur = cartes.Couleur.Noir;
    method(cartes.Point?) x(q: cartes.Point?) { return p ?? q; }
}
method(T) garde<T>(x: T) { return x; }
method(int) plafond<dessin>(x: dessin) { return dessin.MAX; }      // un T passe devant un import
method(cartes.Animal) anime(n: int) { return if (n == 0) cartes.Animal("a") else cartes.Chien("c"); }
method main() {
    let p = cartes.Point { x: 1, y: 2 };
    let g = Garde { };
    g.p = p;
    println("${g.p!} ${Garde.N} ${g.f(p)} ${match (g.e) { cartes.Couleur.Noir => "noir"; else => "?"; }}");
    let c = Coffre<cartes.Point> { x: p };
    let d: Coffre<dessin.Point[]>? = Coffre { x: [dessin.Point { x: 1, y: 1 }] };
    println("${c.x} ${d!.x.length}");
    let m: cartes.Compteur[string] = ["a": cartes.Compteur { n: 1 }];
    println("${m}");
    let f = (q: dessin.Point) => q.y;
    println(f(dessin.Point { x: 0, y: 9 }));
    println(garde<cartes.Couleur>(cartes.Couleur.Autre(3)));
    println(plafond(cartes.Compteur { n: 1 }));
    println(garde(cartes.trace(cartes.TAILLE)));
    for (let i in 1..cartes.TAILLE) { printf("${i}"); }
    println("");
    println(match (4) { cartes.TAILLE..dessin.TAILLE => "entre"; else => "non"; });
    println(match (7) { 0..<cartes.TAILLE => "bas"; cartes.TAILLE..<noms_precis.outils.dessin.TAILLE => "milieu"; else => "haut"; });
    let a = anime(1);
    match (a) { cartes.Chien(x) => println("chien ${x.crie()}"); else => println("autre"); }
    let t = [1, 2, 3].map(cartes.trace).map(x => dessin.trace(x));
    println(t);
    println([1, 2, 3, 4].parallelMap(cartes.trace));
    let tâche = start(() => cartes.somme(2, 3));
    println(tâche.wait());
    let b: cartes.Bruit = Bavard { };
    println(b.bruit());
    let clés: string[cartes.Compteur] = [cartes.Compteur { n: 4 }: "r"];
    println(clés[cartes.Compteur { n: 4 }]!);
    println(cartes.Couleur.Rouge == cartes.Couleur.Noir);
    let paquet = cartes.Pile<cartes.Pile<int>>.vide();
    paquet.push(cartes.Pile { });
    println(paquet.t.length);
    var n = 0;
    n += cartes.TAILLE;
    cartes.Compteur.total += n;
    println(cartes.Compteur.total);
    if (cartes.trace(1) < dessin.trace(2) && dessin.trace(1) > cartes.TAILLE) { println("ok"); }
    try { throw cartes.Raté { pourquoi: "x" }; } catch (e: cartes.Raté) { println(e); } finally { println("fin"); }
}
