// last(), les nombres à virgule en octets et makeExecutable.
method f(t: int[], s: string[], fixe: int[4], n: int) {
    t.last(); //! « last » donne une valeur, et ne change rien ; servez-vous du résultat : let x = ...
    println(t.last(2)); //! « last » attend 0 argument, 1 reçu
    println(t.last(x => x > 1)); //! « last » attend 0 argument, 1 reçu
    println(t.last); //! « last » est une méthode ; pour l'appeler, écrivez last()
    println(t.peek()); //! « int[] » n'a pas de méthode « peek » ; utilisez last()
    println(t.first()); //! « int[] » n'a pas de méthode « first » ; écrivez [0]
    t.last() = 3; //! affectation dans une copie temporaire ; stockez d'abord le résultat dans une « var »
    let a: string = t.last(); //! variable « a » : « string » attendu, « int » reçu ; utilisez string(...) ou "${...}"
    println("abc".last()); //! « string » n'a pas de méthode « last »
    println(t.doubleAt(0)); //! « doubleAt » attend 2 arguments, 1 reçu : doubleAt(place, octets)
    println(t.doubleAt(0, 5)); //! un « double » occupe 4 ou 8 octets, pas 5
    println(t.doubleAt("a", 4)); //! place de « doubleAt » : « int » attendu, « string » reçu
    println(s.doubleAt(0, 4)); //! « doubleAt » s'applique à des octets, donc à un « int[] », pas à un « string[] »
    println(t.readDouble()); //! « int[] » n'a pas de méthode « readDouble » ; utilisez doubleAt(place, octets)
    t.pushDouble("a", 4); //! nombre de « pushDouble » : « double » attendu, « string » reçu
    t.pushLittleDouble(n, 4);
    t.pushDouble(1.5, 2); //! un « double » occupe 4 ou 8 octets, pas 2
    fixe.pushDouble(1.5, 4); //! « pushDouble » change la longueur, mais un « int[4] » a toujours 4 éléments ; utilisez un tableau extensible, écrit avec []
    t.littleDoubleAt(0, 4); //! « littleDoubleAt » donne une valeur, et ne change rien ; servez-vous du résultat : let x = ...
    println(fixe.littleDoubleAt(0, 4) + 1);
    makeExecutable(); //! « makeExecutable » attend 1 argument, 0 reçu : makeExecutable(chemin)
    makeExecutable(3); //! chemin de « makeExecutable » : « string » attendu, « int » reçu ; utilisez string(...) ou "${...}"
    let b: string = makeExecutable("a");
}
method main() { }
