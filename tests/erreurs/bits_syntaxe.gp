// Un opérateur s'écrit d'un seul tenant.
method f(a: int, b: int) {
    println(a > > b); //! Il manque une valeur ici.
}
method g(a: int, b: int) {
    println(a >>>> b); //! Il manque une valeur ici.
}
method h(a: int) {
    println(a < < 1); //! Il manque une valeur ici.
}
method i(a: int) {
    println(a &); //! Il manque une valeur ici.
}
method j(a: int) {
    let f = () => a <<= 1; //! Dans une fonction courte, on ne peut pas changer une variable. Solution : ajoute des accolades, « x => { ... } ».
}
method k(a: int) {
    var x = a;
    let f = () => x >>= 1; //! Dans une fonction courte, on ne peut pas changer une variable. Solution : ajoute des accolades, « x => { ... } ».
}
method l(a: int) {
    var x = a;
    x > >= 1; //! Il manque une valeur ici.
}
method m(a: int) {
    let t: int[a << 1] = []; //! Une taille est un nombre ou une constante, pas un calcul. Solution : donne un nom à ce calcul avec « let TAILLE = ...; ».
}
method main() { }
