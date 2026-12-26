// replace et replaceFirst attendent le texte cherché, puis le nouveau.
let TITRE = "a-b".replace("-", " "); //! elle ne peut pas appeler « replace »
method f(s: string, t: string?, n: int, l: string[], d: string[string]) {
    println(s.replace()); //! « replace » attend 2 arguments, 0 reçu : replace(avant, après)
    println(s.replace("a")); //! « replace » attend 2 arguments, 1 reçu : replace(avant, après)
    println(s.replaceFirst("a", "b", 1)); //! « replaceFirst » attend 2 arguments, 3 reçus : replaceFirst(avant, après)
    println(s.replace(d)); //! « replace » attend 2 arguments, 1 reçu : replace(avant, après)
    println(s.replace("a", n)); //! argument de « replace » : « string » attendu, « int » reçu ; utilisez string(...)
    println(s.replaceFirst(1, "a")); //! argument de « replaceFirst » : « string » attendu, « int » reçu
    println(s.replace("a", t)); //! argument de « replace » : « string » attendu, mais cette valeur peut être null
    println(t.replace("a", "b")); //! cette valeur de type « string? » peut être null
    println(s.replaceAll("a", "b")); //! « string » n'a pas de méthode « replaceAll » ; utilisez replace(avant, après), qui remplace partout
    println(s.remplace("a", "b")); //! « string » n'a pas de méthode « remplace »
    println(n.replace("a", "b")); //! « int » n'a pas de méthode « replace »
    println(l.replace("a", "b")); //! « string[] » n'a pas de méthode « replace »
    println(s.replace); //! « replace » est une méthode ; pour l'appeler, écrivez replace()
    s.replace("a", "b"); //! « replace » ne change pas le texte, elle en donne un nouveau ; écrivez par exemple : texte = texte.replace(...)
    s.replaceFirst("a", "b"); //! « replaceFirst » ne change pas le texte, elle en donne un nouveau
    let x: int = s.replace("a", "b"); //! « int » attendu, « string » reçu
    println(s.split().length); //! « split » attend 1 argument, 0 reçu
}
