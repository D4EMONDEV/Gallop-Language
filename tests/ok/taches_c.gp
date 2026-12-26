// Une tâche peut appeler le C, mais n'a pas les objets que le C a donnés aux autres. Son destructeur ne les ferme donc pas.
extern "taches_c.c" {
    class Poignee;
    method(Poignee) ouvre(v: int);
    method(int) valeur(p: Poignee);
    method ferme(p: Poignee);
    method(int) reste();
    method(int) applique(f: (int) => int, n: int);
}
class Fichier {
    private let p: Poignee;
    let nom: string;
    constructor(nom: string, n: int) { this.nom = nom; p = ouvre(n); }
    method(int) lit() { return valeur(p); }
    destructor() { println("ferme ${nom}"); ferme(p); }
}
method main() {
    let f = Fichier("a", 5);
    let t = start(() => { let g = Fichier("b", 6); return "${f.nom} ${g.lit()}"; });
    println(t.wait());
    println(f.lit());
    println(start(() => applique(n => n * 2, 21)).wait());
    println(reste());
}
