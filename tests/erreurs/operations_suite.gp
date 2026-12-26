class J { let nom: string; var score: int; }

method suite(js: J[], t: int[], n: int?[]) {
    t.insert(1, "a"); //! valeur de « insert » : « int » attendu, « string » reçu
    t.remove(1); //! utilisez removeAt(position)
    t.clear(1); //! « clear » attend 0 argument, 1 reçu
    t.removeAt(); //! « removeAt » attend 1 argument, 0 reçu : removeAt(position)
    t.join(","); //! « join » assemble des string, pas des « int » ; convertissez-les d'abord : map(x => string(x))
    js.join(","); //! « join » assemble des string, pas des « J »
    ["a"].join(3); //! séparateur de « join »
    t.map(x => println(x)); //! ne renvoie aucune valeur
    t.map(x => null); //! impossible de deviner le type des éléments produits par « map »
    t.map(x => []); //! impossible de deviner le type
    t.slice(); //! « slice » attend 1 ou 2 arguments, 0 reçu
    n.sort(); //! « sort » ne sait pas classer des « int? »
    n.contains(1); //! « contains » ne sait pas comparer des « int? »
    n.map(x => x + 1); //! peut être null
    let d: double[] = t.map(x => x); //! « double[] » attendu, « int[] » reçu
    println(js.find(j => j.score == 1).nom); //! peut être null
    println(t.sort); //! « sort » est une méthode
    "abc".map(c => c); //! « string » n'a pas de méthode « map »
}

method main() {}
