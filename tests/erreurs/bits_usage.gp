// Décaler d'un nombre négatif, comparer sans parenthèses, changer sur place.
method f(a: int, b: int, d: double, v: bool, m: int?, s: string?) {
    println(a << -1); //! « << » attend un nombre de bits positif, et tu donnes -1. Solution : pour décaler à droite, écris « >> ».
    println(a >> -2); //! « >> » attend un nombre de bits positif, et tu donnes -2. Solution : pour décaler à gauche, écris « << ».
    if (a & 1) { } //! Pour la condition, j'attendais un « bool », et tu donnes un « int ». Solution : compare ce nombre, « (...) != 0 ».
    if (a & b && v) { } //! Pour chaque côté de « && », j'attendais un « bool », et tu donnes un « int ». Solution : compare ce nombre, « (...) != 0 ».
    while (a) { } //! Pour la condition, j'attendais un « bool », et tu donnes un « int ». Solution : compare ce nombre, « (...) != 0 ».
    if (a > 0 & b > 0) { } //! « > » ne s'applique pas à un « bool » et un « int ». Pourquoi : « & » se calcule avant « > ». Solution : entre deux conditions, écris « && ».
    if (a == 0 | b == 0) { } //! » se calcule avant « == ». Solution : entre deux conditions, écris «
    if (s != null & m != null) { } //! « & » ne s'applique pas à un « null » et un « int? ». Solution : il faut deux int, ou deux bool ; entre deux conditions, écris « && ».
    if (m == null | v) { } //! » ne s'applique pas à un « null » et un « bool ». Solution : il faut deux int, ou deux bool ; entre deux conditions, écris «
    var x = 1;
    x &= d; //! Pour cette affectation, j'attendais un « int », et tu donnes un « double ». Solution : convertis-le avec « int(...) ».
    x <<= v; //! Pour cette affectation, j'attendais un « int », et tu donnes un « bool ».
    x >>= -1; //! « >> » attend un nombre de bits positif, et tu donnes -1. Solution : pour décaler à gauche, écris « << ».
    x |= m; //! Pour cette affectation, j'attendais un « int », mais cette valeur, de type « int? », est peut-être null. Solution : teste-la d'abord avec « != null », ou utilise « ?? » ou « ! ».
    var y = 1.5;
    y |= 1; //! = » ne s'applique pas à un « double ». Solution : il faut deux int, ou deux bool.
    y <<= 1; //! « <<= » ne s'applique pas à un « double ». Solution : il faut deux int.
    var w = true;
    w <<= 1; //! « <<= » ne s'applique pas à un « bool ». Solution : il faut deux int.
    w &= 1; //! Pour cette affectation, j'attendais un « bool », et tu donnes un « int ».
    var t = "a";
    t ^= "b"; //! « ^= » ne s'applique pas à un « string ». Solution : il faut deux int, ou deux bool.
    let i: int = a & b == 0; //! Pour la variable « i », j'attendais un « int », et tu donnes un « bool ».
}
method main() { }
