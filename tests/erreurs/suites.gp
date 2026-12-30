let ZERO = 0;
method rien() {}
method f(n: int?, m: int, d: double) {
    for (let i in 0..n) {} //! Pour la fin de la suite, j'attendais un « int », mais cette valeur, de type « int? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
    for (let i in d..3) {} //! Pour le début de la suite, j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    for (let i in "a".."z") {} //! Pour le début de la suite, j'attendais un « int », et tu donnes un « string ». | Pour la fin de la suite, j'attendais un « int », et tu donnes un « string ».
    for (let i in 'a'..5) {} //! Pour la fin de la suite, j'attendais un « char », et tu donnes un « int ».
    for (let i in 5..'a') {} //! Pour le début de la suite, j'attendais un « char », et tu donnes un « int ».
    for (let i in 0..5 by 0) {} //! Le pas d'une suite ne peut pas être 0. Pourquoi : elle n'avancerait jamais.
    for (let i in 0..m by ZERO) {} //! Le pas d'une suite ne peut pas être 0. Pourquoi : elle n'avancerait jamais.
    for (let c in 'a'..'c' by 'b') {} //! Pour le pas de la suite, j'attendais un « int », et tu donnes un « char ».
    for (let i in 0..5 by 1.5) {} //! Pour le pas de la suite, j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    for (let i in 5) {} //! « for ... in » parcourt un tableau, un dictionnaire, un texte ou une suite, pas un « int ». Solution : pour compter, écris « 0..<n ».
    for (let i in d) {} //! « for ... in » parcourt un tableau, un dictionnaire, un texte ou une suite, pas un « double ».
    for (let i in 0..5) { i = 3; } //! Tu ne peux pas changer « i » : la boucle lui donne sa valeur à chaque tour. Solution : copie « i » dans une « var ».
    for (let i in 0..i) {} //! Je ne connais pas le nom « i ».
    for (let i in 0..rien()) {} //! Cet appel ne renvoie aucune valeur.
    for (let i in absent..5) { m.rien(); } //! Je ne connais pas le nom « absent ». | « int » n'a pas de méthode « rien ».
    println(i); //! Je ne connais pas le nom « i ».
    for (let i in 5) { let s: string = i; } //! « for ... in » parcourt un tableau, un dictionnaire, un texte ou une suite, pas un « int ». Solution : pour compter, écris « 0..<n ».
}
