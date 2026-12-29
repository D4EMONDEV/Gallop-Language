method main() {
    let a = [1, 2];
    [[1]].flatten(); //! « flatten » donne une valeur, et ne change rien. Solution : garde le résultat, « let x = ... ».
    let s = a.flatten(); //! « flatten » réunit des tableaux, et les éléments de ce « int[] » n'en sont pas.
    let r = ["a"].flatten(); //! « flatten » réunit des tableaux, et les éléments de ce « string[] » n'en sont pas. Solution : pour assembler des textes, écris « join("") ».
    let q = [[1], null].flatten(); //! « flatten » réunit des tableaux, et les éléments de ce « int[]?[] » n'en sont pas tous : certains peuvent être null.
    a.concat(a); //! « int[] » n'a pas de méthode « concat ». Solution : écris « a + b » pour un nouveau tableau, ou « a.pushAll(b) » pour l'ajouter au même.
    a.addAll(a); //! « int[] » n'a pas de méthode « addAll ». Solution : utilise « pushAll(tableau) ».
    a.append(a); //! « int[] » n'a pas de méthode « append ». Solution : utilise « pushAll(tableau) ».
    a.append(1); //! « int[] » n'a pas de méthode « append ». Solution : utilise « push(valeur) ».
    a.splice(1, a); //! « int[] » n'a pas de méthode « splice ». Solution : utilise « insertAll(position, tableau) ».
    println(a.flat()); //! « int[] » n'a pas de méthode « flat ». Solution : utilise « flatten() ».
    var d = ["a": 1];
    d += ["b": 2]; //! « += » ne s'applique pas à un « int[string] ». Solution : pour ajouter les clés d'un autre, écris « d.setAll(["b": 2]) ».
    d += 1; //! « += » ne s'applique pas à un « int[string] ». Solution : écris « d[clé] = valeur ».
    let p = d + d; //! « + » ne s'applique pas à un « int[string] » et un « int[string] ». Solution : pour réunir deux dictionnaires, écris « let tout = a.copy(); », puis « tout.setAll(b); ».
    d.setAll([1: 2]); //! Pour une clé de dictionnaire, j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    d.setAll([1: 2].copy()); //! Pour l'argument de « setAll », j'attendais un « int[string] », et tu donnes un « int[int] ».
    d.setAll(); //! « setAll » attend 1 argument, et tu n'en donnes pas.
    d.merge(d); //! « int[string] » n'a pas de méthode « merge ». Solution : utilise « setAll(autre) ».
    d.put("a", 1); //! « int[string] » n'a pas de méthode « put ». Solution : pour ajouter une valeur, écris « dictionnaire[clé] = valeur ».
}
