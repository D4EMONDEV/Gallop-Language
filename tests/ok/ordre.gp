// L'évaluation se fait toujours de gauche à droite.
class Compteur {
    var n: int = 0;
    var texte: string = "a";

    method(int) suivant() {
        n++;
        return n;
    }

    method(string) change(t: string) {
        texte = t;
        return texte;
    }

    method(int) melange() {
        return n + 100 * suivant() + 10000 * n;
    }

    method(int) calculPuisAppel() {
        return (n + 1) * 1 + suivant() * 0 + (n + 1) * 0;
    }
}

method(int) trace(nom: string, valeur: int) {
    printf("${nom} ");
    return valeur;
}

method(bool) dire(nom: string, b: bool) {
    printf("${nom} ");
    return b;
}

method trois(a: int, b: int, c: int) {
    println("= ${a}${b}${c}");
}

struct Paire {
    a: int;
    b: int;
}

method main() {
    let c = Compteur {};
    trois(c.suivant(), c.suivant(), c.suivant());
    trois(trace("x", 1), trace("y", 2), trace("z", 3));
    println("${c.suivant()} ${c.n} ${c.suivant()} ${c.n}");
    c.n = 1;
    println("${c.melange()}");
    c.n = 5;
    println("${c.calculPuisAppel()}");

    // Le texte lu avant l'appel n'est pas affecté par l'appel.
    println("${c.texte}-${c.change("b")}-${c.texte}");
    println(c.texte + c.change("c" + c.texte) + c.texte);

    // && et || n'évaluent pas l'opérande droit inutilement.
    if (dire("A", false) && dire("B", true)) { printf("non"); }
    if (dire("C", true) || dire("D", true)) { println("oui"); }
    if (dire("E", true) && (dire("F", false) || dire("G", true))) { println("oui"); }
    let bizarre = dire("H", false) || !dire("I", false) && dire("J", true);
    println("${bizarre}");

    // Les champs sont évalués dans l'ordre où ils sont écrits.
    let p = Paire { b: trace("b", 1), a: trace("a", 2) };
    println("${p.a}${p.b}");
}
