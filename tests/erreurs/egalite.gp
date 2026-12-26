// « == » compare champ par champ : il refuse ce qui contient une fonction, même dans un tableau ou un dictionnaire.
struct Equipe { nom: string; regles: ((int) => int)[]; }
struct Tournoi { ville: string; a: Equipe; }
struct Grille { cases: ((int) => int)[][3]; }
struct Bouton { x: int; clic: (int) => int; }
struct Index { pages: (() => void)?[string]; }
enum Arbre { Feuille, Branche(fils: Arbre[], action: () => void) }
struct Jardin { arbre: Arbre?; }
struct P { x: int; }
struct Q { x: int; }
enum Forme { Vide, Rond(r: double) }

method composes(e: Equipe, t: Tournoi, g: Grille, b: Bouton, i: Index, a: Arbre, j: Jardin) {
    println(e == e); //! « == » ne compare pas les « Equipe » : le champ « regles » est de type « ((int) => int)[] »
    println(t != t); //! « != » ne compare pas les « Tournoi » : le champ « a » est de type « Equipe », dont le champ « regles » est de type « ((int) => int)[] »
    println(g == g); //! le champ « cases » est de type « ((int) => int)[][3] »
    println(b == b); //! le champ « clic » est de type « (int) => int »
    println(i == i); //! le champ « pages » est de type « (() => void)?[string] »
    println(a == a); //! « == » ne compare pas les « Arbre » : la donnée « action » de « Branche » est de type « () => void »
    println(j == j); //! le champ « arbre » est de type « Arbre? », dont la donnée « action » de « Branche » est de type « () => void »
    println(g.cases == g.cases); //! « == » ne s'applique pas à « ((int) => int)[][3] » et « ((int) => int)[][3] »
    println([e].contains(e)); //! « contains » ne sait pas comparer des « Equipe » : le champ « regles » est de type « ((int) => int)[] » ; utilisez find ou any
    println(e.nom == e.nom);
}

method absents(e: Equipe?, a: Arbre?, autre: Equipe, f: ((int) => int)?) {
    println(e == e); //! « == » ne compare pas les « Equipe » : le champ « regles » est de type « ((int) => int)[] »
    println(e != autre); //! « != » ne compare pas les « Equipe »
    println(a == Arbre.Feuille); //! « == » ne compare pas les « Arbre »
    println(f == f); //! « == » ne s'applique pas à « ((int) => int)? » et « ((int) => int)? »
    println(e == null || f == null);
}

method types(p: P, q: Q, n: P?, f: Forme, g: Forme?, t: int[3], u: int[2]) {
    println(p == q); //! « == » ne s'applique pas à « P » et « Q »
    println(n == q); //! « == » ne s'applique pas à « P? » et « Q »
    println(n < n); //! cette valeur de type « P? » peut être null
    println(g == n); //! « == » ne s'applique pas à « Forme? » et « P? »
    println(p == null); //! cette valeur de type « P » n'est jamais null
    println(f == P { x: 1 }); //! « == » ne s'applique pas à « Forme » et « P »
    println(p == 1); //! « == » ne s'applique pas à « P » et « int »
    if (n != null && g != null) { println(n == p && f == g); }
}
