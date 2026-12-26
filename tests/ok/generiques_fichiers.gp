// Des types génériques d'un autre fichier, avec des types que ce fichier-là ne connaît pas.
import generiques_fichiers.pile;

class Element { let valeur: int; method(string) toString() { return "élément ${valeur}"; } }  // un autre Element
class Cachee { }

method main() {
    let p = Pile<Element> { };
    p.empile(Element { valeur: 1 });
    p.empile(Element { valeur: 2 });
    println(p.contenu());
    println(p.depile()!);
    println(p.taille());
    println(pareil(Element { valeur: 7 }));
    let q = pileDe(["a", "b"]);
    println(q.contenu().map(e => e.nom));
    println(pareil(3) + 1);
}
