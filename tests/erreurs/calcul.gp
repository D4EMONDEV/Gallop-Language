// Les fonctions de calcul ne prennent que des nombres.
method f(n: int?, i: int, t: int[], q: float) {
    println(sqrt("a")); //! « sqrt » attend un nombre, et tu donnes un « string ».
    println(sqrt(n)); //! Cette valeur, de type « int? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
    println(sqrt()); //! « sqrt » attend 1 argument, et tu n'en donnes pas. Solution : écris « sqrt(nombre) ».
    println(atan2(1)); //! « atan2 » attend 2 arguments, et tu en donnes 1. Solution : écris « atan2(y, x) ».
    println(max(1, "a")); //! « max » attend un nombre, et tu donnes un « string ».
    println(min('a', 1)); //! « min » attend un nombre, et tu donnes un « char ».
    println(max(t)); //! « max » compare deux nombres. Solution : pour un tableau, écris « tableau.max() ».
    println(min(1, 2, 3)); //! « min » compare deux nombres, et tu en donnes 3. Solution : écris « [1, 2, 3].min()! », qui cherche dans un tableau.
    println(round(i)); //! « round » arrondit un nombre à virgule, et ce nombre est déjà un « int ».
    println(floor(i / 2)); //! « floor » arrondit un nombre à virgule, et ce nombre est déjà un « int ». Pourquoi : « / » entre deux int coupe la virgule. Solution : écris « double(a) / b ».
    println(pow(2, -1)); //! Avec deux int, « pow » donne un int : l'exposant ne peut pas être négatif. Solution : pour un résultat à virgule, écris « pow(2.0, -1) ».
    println(pow(2, "a")); //! « pow » attend un nombre, et tu donnes un « string ».
    let k = sqrt; //! « sqrt » n'est pas une valeur. Solution : écris « x => sqrt(x) ».
    let m = max; //! « max » n'est pas une valeur. Solution : écris « (x, y) => max(x, y) ».
    let j: int = sqrt(4.0); //! Pour la variable « j », j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    let z: float = sqrt(q); //! Pour la variable « z », j'attendais un « float », et tu donnes un « double ». Solution : convertis-le avec « float(...) ».
    println(Math.sqrt(2.0)); //! Je ne connais pas le nom « Math ». Solution : les fonctions de calcul s'écrivent directement, comme « sqrt(2.0) ».
    println(sum(t)); //! Je ne connais pas la méthode « sum ». Solution : écris « tableau.sum() ».
    println(pi); //! Je ne connais pas le nom « pi ». Solution : écris « PI ».
}
