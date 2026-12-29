// replace et replaceFirst attendent le texte cherché, puis le nouveau.
let TITRE = "a-b".replace("-", " "); //! Une constante ne peut pas appeler « replace ». Pourquoi : elle est calculée avant de lancer le programme.
method f(s: string, t: string?, n: int, l: string[], d: string[string]) {
    println(s.replace()); //! « replace » attend 2 arguments, et tu n'en donnes pas. Solution : écris « replace(avant, après) ».
    println(s.replace("a")); //! « replace » attend 2 arguments, et tu en donnes 1. Solution : écris « replace(avant, après) ».
    println(s.replaceFirst("a", "b", 1)); //! « replaceFirst » attend 2 arguments, et tu en donnes 3. Solution : écris « replaceFirst(avant, après) ».
    println(s.replace(d)); //! « replace » attend 2 arguments, et tu en donnes 1. Solution : écris « replace(avant, après) ».
    println(s.replace("a", n)); //! Pour l'argument de « replace », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    println(s.replaceFirst(1, "a")); //! Pour l'argument de « replaceFirst », j'attendais un « string », et tu donnes un « int ». Solution : utilise « string(...) » ou « "${...}" ».
    println(s.replace("a", t)); //! Pour l'argument de « replace », j'attendais un « string », mais cette valeur, de type « string? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
    println(t.replace("a", "b")); //! Cette valeur, de type « string? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    println(s.replaceAll("a", "b")); //! « string » n'a pas de méthode « replaceAll ». Solution : utilise « replace(avant, après) », qui remplace partout.
    println(s.remplace("a", "b")); //! « string » n'a pas de méthode « remplace ».
    println(n.replace("a", "b")); //! « int » n'a pas de méthode « replace ».
    println(l.replace("a", "b")); //! « string[] » n'a pas de méthode « replace ».
    println(s.replace); //! « replace » est une méthode. Solution : pour l'appeler, écris « replace() ».
    s.replace("a", "b"); //! « replace » ne change pas le texte, elle en donne un nouveau. Solution : écris par exemple « texte = texte.replace(...) ».
    s.replaceFirst("a", "b"); //! « replaceFirst » ne change pas le texte, elle en donne un nouveau. Solution : écris par exemple « texte = texte.replaceFirst(...) ».
    let x: int = s.replace("a", "b"); //! Pour la variable « x », j'attendais un « int », et tu donnes un « string ».
    println(s.split().length); //! « split » attend 1 argument, et tu n'en donnes pas.
}
