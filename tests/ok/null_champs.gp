// Un champ laissé à null pendant qu'un autre objet se crée, au milieu d'un choix.
struct Point { nom: string?; x: int; }
class Noeud { let suivant: Noeud?; let ami: Noeud?; var p: Point = Point { x: 3 }; destructor() { println("fin"); } }
method(int?) rien() { return null; }
method main() {
    let a = Point { nom: null, x: rien() ?? Noeud { }.p.x };
    let b = [Point { nom: null, x: if (a.x > 2) Noeud { }.p.x + 1 else 0 }; 2];
    let c = Noeud { ami: null, p: Point { nom: null, x: match (a.x) { 3 => Noeud { ami: null }.p.x; else => 0; } } };
    println("${a.x} ${b[1].x} ${c.p.x}");
}
