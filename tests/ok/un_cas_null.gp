// Après « is », une valeur qui peut être null ne l'est plus ; et les noms donnés gardent leurs objets en vie.
enum Arbre { Feuille(n: int), Noeud(gauche: Boite, droite: Boite) }
class Boite { var a: Arbre?; destructor() { if (a is Feuille(n)) { println("fin ${n}"); } } }
interface Qui { }
class Bavard implements Qui { let nom: string; destructor() { println("adieu ${nom}"); } }
class Chaise { var qui: Qui?; }
interface Forme { method(double) aire(); }
class Carre implements Forme { let c: double; method(double) aire() { return c * c; } }
class Cube extends Carre { method(double) volume() { return c * aire(); } }

method(int) total(a: Arbre?) {
    if (a is null) { return 0; }
    if (a is Noeud(g, d)) { return total(g.a) + total(d.a); }
    return if (a is Feuille(n)) n else -1;
}

method(string) genre(f: Forme?) {
    if (f is Cube(c) && c.volume() > 100) { return "gros cube ${c.volume()}"; }
    if (f is Cube) { return "cube ${f.aire()}"; }
    if (f is Carre(c)) { return "carré ${c.aire()}"; }
    return if (f is null) "rien" else "autre";
}

method(int?) nombre(texte: string) { println("lu ${texte}"); return texte.toInt(); }

method main() {
    let petit = Boite { a: Arbre.Feuille(3) };
    let grand = Boite { a: Arbre.Noeud(petit, Boite { a: Arbre.Feuille(4) }) };
    println(total(grand.a));
    println(total(null));
    if (grand.a is Noeud(_, d) && d.a is Feuille(n)) { grand.a = null; println("${n} ${total(d.a)}"); }

    println([genre(Cube { c: 5 }), genre(Cube { c: 2 }), genre(Carre { c: 2 }), genre(null)].join(", "));

    let chaise = Chaise { qui: Bavard { nom: "Léo" } };
    if (chaise.qui is Bavard(b)) { chaise.qui = null; println("encore ${b.nom}"); }
    println("parti");
    if (chaise.qui is Bavard) { println("?"); } else { println("personne"); }
    println(nombre("12") is 10..20);
    println(nombre("deux") is 10..20);
    println(nombre("7") is null || nombre("8") is 8);
    if (nombre("5") is 1..5 && nombre("6") is null) { println("?"); }
    let mots = ["un": 1, "trois": 3];
    println(["un", "deux", "trois"].filter(m => mots[m] is null || mots[m] is 3));
}
