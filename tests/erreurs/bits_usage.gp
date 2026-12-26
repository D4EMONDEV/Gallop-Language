// Décaler d'un nombre négatif, comparer sans parenthèses, changer sur place.
method f(a: int, b: int, d: double, v: bool, m: int?, s: string?) {
    println(a << -1); //! « << » attend un nombre de bits positif, -1 reçu ; pour décaler à droite : >>
    println(a >> -2); //! « >> » attend un nombre de bits positif, -2 reçu ; pour décaler à gauche : <<
    if (a & 1) { } //! condition : « bool » attendu, « int » reçu ; comparez ce nombre : (...) != 0
    if (a & b && v) { } //! opérande de « && » : « bool » attendu, « int » reçu
    while (a) { } //! condition : « bool » attendu, « int » reçu ; comparez ce nombre : (...) != 0
    if (a > 0 & b > 0) { } //! « > » ne s'applique pas à « bool » et « int » ; « & » se calcule avant « > » ; entre deux conditions, écrivez &&
    if (a == 0 | b == 0) { } //! » se calcule avant « == » ; entre deux conditions, écrivez
    if (s != null & m != null) { } //! « & » ne s'applique pas à « null » et « int? » ; il faut deux int, ou deux bool ; entre deux conditions, écrivez &&
    if (m == null | v) { } //! » ne s'applique pas à « null » et « bool » ; il faut deux int, ou deux bool ; entre deux conditions, écrivez
    var x = 1;
    x &= d; //! affectation : « int » attendu, « double » reçu ; conversion explicite : int(...)
    x <<= v; //! affectation : « int » attendu, « bool » reçu
    x >>= -1; //! « >> » attend un nombre de bits positif, -1 reçu ; pour décaler à gauche : <<
    x |= m; //! affectation : « int » attendu, mais cette valeur peut être null ; testez-la avec « != null », ou utilisez « ?? » ou « ! »
    var y = 1.5;
    y |= 1; //! = » ne s'applique pas à « double » ; il faut deux int, ou deux bool
    y <<= 1; //! « <<= » ne s'applique pas à « double » ; il faut deux int
    var w = true;
    w <<= 1; //! « <<= » ne s'applique pas à « bool » ; il faut deux int
    w &= 1; //! affectation : « bool » attendu, « int » reçu
    var t = "a";
    t ^= "b"; //! « ^= » ne s'applique pas à « string » ; il faut deux int, ou deux bool
    let i: int = a & b == 0; //! variable « i » : « int » attendu, « bool » reçu
}
method main() { }
