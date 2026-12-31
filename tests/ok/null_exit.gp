// « ?? exit(...) » arrête le programme si la valeur est null, comme « ?? return » s'en va d'une méthode.
class Boite {
    let nom: string;
    destructor() { println("fin de ${nom}"); }
}
struct Gros { a: int; b: string; c: double; }

method(Gros?) gros(n: int) { return if (n > 2) null else Gros { a: n, b: "g${n}", c: 1.5 }; }
method(string?) mot(n: int) { return if (n > 1) null else "mot ${n}"; }

method(int) lire(n: int) {
    let b = Boite { nom: "boite ${n}" };
    let t = mot(n) ?? exit(4);
    println(t + ", " + b.nom);
    return t.length;
}

method main() {
    let g = gros(1) ?? exit(1);
    println(g.b);
    let ages = ["Zoé": 12];
    let z: int = ages["Zoé"] ?? exit(2);
    println(z + 1);
    println([mot(0) ?? exit(3), "b"].join(","));
    let f = (n: int) => mot(n) ?? exit(5);
    println(f(1));
    mot(1) ?? exit(6);
    let x = if (z > 3) 3 else null;
    x ?? exit(7);
    println(x + 1);                         // x n'est plus null
    println((ages["Zoé"] ?? exit(8)) * 2);
    println(ages["Léa"] ?? ages["Zoé"] ?? exit(9));
    for (let i in 0..5) { println(lire(i)); }
    println("jamais");
}
