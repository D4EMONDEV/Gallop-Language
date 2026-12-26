// Les fonctions de calcul ne prennent que des nombres.
method f(n: int?, i: int, t: int[], q: float) {
    println(sqrt("a")); //! « sqrt » attend un nombre, pas « string »
    println(sqrt(n)); //! cette valeur de type « int? » peut être null
    println(sqrt()); //! « sqrt » attend 1 argument, 0 reçu : sqrt(nombre)
    println(atan2(1)); //! « atan2 » attend 2 arguments, 1 reçu : atan2(y, x)
    println(max(1, "a")); //! « max » attend un nombre, pas « string »
    println(min('a', 1)); //! « min » attend un nombre, pas « char »
    println(max(t)); //! « max » compare deux nombres ; pour un tableau, écrivez tableau.max()
    println(min(1, 2, 3)); //! « min » attend 2 arguments, 3 reçus : min(a, b)
    println(round(i)); //! « round » arrondit un nombre à virgule, et ce nombre est déjà un « int »
    println(floor(i / 2)); //! coupe la virgule ; écrivez double(a) / b
    println(pow(2, -1)); //! l'exposant ne peut pas être négatif
    println(pow(2, "a")); //! « pow » attend un nombre, pas « string »
    let k = sqrt; //! « sqrt » n'est pas une valeur ; écrivez x => sqrt(x)
    let m = max; //! « max » n'est pas une valeur ; écrivez (x, y) => max(x, y)
    let j: int = sqrt(4.0); //! « int » attendu, « double » reçu
    let z: float = sqrt(q); //! « float » attendu, « double » reçu
    println(Math.sqrt(2.0)); //! nom inconnu « Math » ; les fonctions de calcul s'écrivent directement : sqrt(2.0)
    println(sum(t)); //! méthode inconnue « sum » ; écrivez tableau.sum()
    println(pi); //! nom inconnu « pi » ; écrivez PI
}
