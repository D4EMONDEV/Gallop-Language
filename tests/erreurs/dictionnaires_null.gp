method f(d: int[string]) {}
method f(d: int[char]) {}

method suite(t: int[string]?) {
    println(t["a"]!); //! Cette valeur, de type « int[string]? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
    println(t.length); //! Cette valeur, de type « int[string]? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    for (let k in t) {} //! « for ... in » parcourt un tableau, un dictionnaire, un texte ou une suite, pas un « int[string]? ».
    if (["a": 1] < ["a": 1]) {} //! « < » ne s'applique pas à un « int[string] » et un « int[string] ».
    f([]); //! Plusieurs méthodes « f » acceptent ([]), et je ne sais pas laquelle choisir.
    println(["a": 1].length["b"]); //! « [ ] » s'applique aux tableaux, aux dictionnaires et aux textes, pas à « int ».
}

method main() {}
