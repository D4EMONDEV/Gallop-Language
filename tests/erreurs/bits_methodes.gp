// toBinary, toHex, countBits et lowestBit : sur un int seulement.
method(string) int.toHex() { return ""; } //! « int » a déjà une méthode « toHex » ; donnez un autre nom à votre méthode
method f(n: int, d: double, m: int?, c: char, v: bool) {
    println(d.toBinary()); //! « double » n'a pas de méthode « toBinary »
    println(m.toHex()); //! cette valeur de type « int? » peut être null ; testez-la avec « != null », ou utilisez « ?. », « ?? » ou « ! »
    println(c.toHex()); //! « char » n'a pas de méthode « toHex »
    println(v.countBits()); //! « bool » n'a pas de méthode « countBits »
    println(n.toHex("a")); //! nombre de chiffres de « toHex » : « int » attendu, « string » reçu
    println(n.toBinary(8, '0')); //! « toBinary » attend au plus un nombre de chiffres, 2 arguments reçus : toBinary(8)
    println(n.toHex(2.5)); //! nombre de chiffres de « toHex » : « int » attendu, « double » reçu ; conversion explicite : int(...)
    println(n.countBits(1)); //! « countBits » n'attend aucun argument, 1 reçu : countBits()
    println(n.lowestBit() + 1); //! « + » : cette valeur de type « int? » peut être null ; testez-la d'abord avec « != null », ou donnez une autre valeur avec « ?? »
    println(-5.toHex()); //! « - » ne s'applique pas à « string » ; pour un nombre négatif : (-5).toHex(...)
    println(n.toHexString()); //! « int » n'a pas de méthode « toHexString » ; utilisez toHex()
    println(n.bitCount()); //! « int » n'a pas de méthode « bitCount » ; utilisez countBits()
    println(n.trailingZeros()); //! « int » n'a pas de méthode « trailingZeros » ; utilisez lowestBit()
    n.toBinary(); //! « toBinary » ne change pas le nombre ; servez-vous du résultat : let x = n.toBinary()
    n.countBits(); //! « countBits » ne change pas le nombre ; servez-vous du résultat : let x = n.countBits()
    let x: int = n.toHex(); //! variable « x » : « int » attendu, « string » reçu
}
method main() { }
