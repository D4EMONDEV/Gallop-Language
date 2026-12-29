// toBinary, toHex, countBits et lowestBit : sur un int seulement.
method(string) int.toHex() { return ""; } //! « int » a déjà une méthode « toHex ». Solution : donne un autre nom à ta méthode.
method f(n: int, d: double, m: int?, c: char, v: bool) {
    println(d.toBinary()); //! « double » n'a pas de méthode « toBinary ».
    println(m.toHex()); //! Cette valeur, de type « int? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?. », « ?? » ou « ! ».
    println(c.toHex()); //! « char » n'a pas de méthode « toHex ».
    println(v.countBits()); //! « bool » n'a pas de méthode « countBits ».
    println(n.toHex("a")); //! Pour le nombre de chiffres de « toHex », j'attendais un « int », et tu donnes un « string ».
    println(n.toBinary(8, '0')); //! « toBinary » attend au plus un nombre de chiffres, et tu en donnes 2. Solution : écris « toBinary(8) ».
    println(n.toHex(2.5)); //! Pour le nombre de chiffres de « toHex », j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    println(n.countBits(1)); //! « countBits » n'attend aucun argument, et tu en donnes 1. Solution : écris « countBits() ».
    println(n.lowestBit() + 1); //! « + » ne marche pas avec null, et cette valeur de type « int? » peut l'être. Solution : teste-la d'abord avec « != null », ou donne une autre valeur avec « ?? ».
    println(-5.toHex()); //! « - » ne s'applique pas à un « string ». Solution : pour un nombre négatif, écris « (-5).toHex(...) ».
    println(n.toHexString()); //! « int » n'a pas de méthode « toHexString ». Solution : utilise « toHex() ».
    println(n.bitCount()); //! « int » n'a pas de méthode « bitCount ». Solution : utilise « countBits() ».
    println(n.trailingZeros()); //! « int » n'a pas de méthode « trailingZeros ». Solution : utilise « lowestBit() ».
    n.toBinary(); //! « toBinary » ne change pas le nombre, elle en donne un autre. Solution : garde le résultat, « let x = n.toBinary() ».
    n.countBits(); //! « countBits » ne change pas le nombre, elle en donne un autre. Solution : garde le résultat, « let x = n.countBits() ».
    let x: int = n.toHex(); //! Pour la variable « x », j'attendais un « int », et tu donnes un « string ».
}
method main() { }
