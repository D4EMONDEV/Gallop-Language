method main() {
    let a = [1, 2];
    [[1]].flatten(); //! « flatten » donne une valeur, et ne change rien ; servez-vous du résultat : let x = ...
    let s = a.flatten(); //! « flatten » réunit des tableaux, et les éléments de ce « int[] » n'en sont pas
    let r = ["a"].flatten(); //! n'en sont pas ; pour assembler des textes : join("")
    let q = [[1], null].flatten(); //! « flatten » réunit des tableaux, et les éléments de ce « int[]?[] » n'en sont pas tous : certains peuvent être null
    a.concat(a); //! « int[] » n'a pas de méthode « concat » ; écrivez a + b pour un nouveau tableau, ou a.pushAll(b) pour l'ajouter au même
    a.addAll(a); //! « int[] » n'a pas de méthode « addAll » ; utilisez pushAll(tableau)
    a.append(a); //! « int[] » n'a pas de méthode « append » ; utilisez pushAll(tableau)
    a.append(1); //! « int[] » n'a pas de méthode « append » ; utilisez push(valeur)
    a.splice(1, a); //! « int[] » n'a pas de méthode « splice » ; utilisez insertAll(position, tableau)
    println(a.flat()); //! « int[] » n'a pas de méthode « flat » ; utilisez flatten()
    var d = ["a": 1];
    d += ["b": 2]; //! « += » ne s'applique pas à « int[string] » ; pour ajouter les clés d'un autre : d.setAll(["b": 2])
    d += 1; //! « += » ne s'applique pas à « int[string] » ; écrivez d[clé] = valeur
    let p = d + d; //! ; pour réunir deux dictionnaires : let tout = a.copy(); tout.setAll(b);
    d.setAll([1: 2]); //! clé de dictionnaire : « string » attendu, « int » reçu
    d.setAll([1: 2].copy()); //! argument de « setAll » : « int[string] » attendu, « int[int] » reçu
    d.setAll(); //! « setAll » attend 1 argument, 0 reçu
    d.merge(d); //! « int[string] » n'a pas de méthode « merge » ; utilisez setAll(autre)
    d.put("a", 1); //! « int[string] » n'a pas de méthode « put » ; pour ajouter une valeur : dictionnaire[clé] = valeur
}
