// « == » entre tableaux extensibles, entre dictionnaires, et entre struct qui en contiennent.
struct Equipe { nom: string; regles: ((int) => int)[]; }
struct Marque { nom: string; scores: int[]; }

method extensibles(l: int[], d: double[], m: int[string], n: int[]?, e: Equipe[], a: Marque, t: int[3]) {
    println(e == e); //! « == » ne compare pas les « Equipe[] » : le champ « regles » est de type « ((int) => int)[] »
    println(["a": e] == ["a": e]); //! « == » ne compare pas les « Equipe[][string] » : le champ « regles »
    println([(x: int) => x] == [(x: int) => x]); //! « == » ne s'applique pas à « ((int) => int)[] »
    println(l == d); //! « == » ne s'applique pas à « int[] » et « double[] »
    println(l == [1.5]); //! « == » ne s'applique pas à « int[] » et « double[] »
    println(l == ["a"]); //! « == » ne s'applique pas à « int[] » et « string[] »
    println(l == t); //! « == » ne s'applique pas à « int[] » et « int[3] »
    println(l == m); //! « == » ne s'applique pas à « int[] » et « int[string] »
    println(m == [1: 1]); //! « == » ne s'applique pas à « int[string] » et « int[int] »
    println(n == [1] || [] != n);
    println(n == ["a"]); //! « == » ne s'applique pas à « int[]? » et « string[] »
    println(l == null); //! cette valeur de type « int[] » n'est jamais null
    println(l == 1); //! « == » ne s'applique pas à « int[] » et « int »
    println([] == []); //! « == » ne s'applique pas à « [] » et « [] »
    println(l < l); //! « < » ne s'applique pas à « int[] » et « int[] »
}

method cles(a: Marque) {
    let points = [a: 1]; //! « Marque » ne peut pas servir de clé de dictionnaire : le champ « scores » est de type « int[] »
    if (a == Marque { nom: "a", scores: [] } && a.scores == []) { println([a].contains(a)); }
}
