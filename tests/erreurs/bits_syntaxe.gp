// Un opérateur s'écrit d'un seul tenant.
method f(a: int, b: int) {
    println(a > > b); //! expression attendue
}
method g(a: int, b: int) {
    println(a >>>> b); //! expression attendue
}
method h(a: int) {
    println(a < < 1); //! expression attendue
}
method i(a: int) {
    println(a &); //! expression attendue
}
method j(a: int) {
    let f = () => a <<= 1; //! dans une fonction, une affectation s'écrit entre accolades : x => { ... }
}
method k(a: int) {
    var x = a;
    let f = () => x >>= 1; //! dans une fonction, une affectation s'écrit entre accolades : x => { ... }
}
method l(a: int) {
    var x = a;
    x > >= 1; //! expression attendue
}
method m(a: int) {
    let t: int[a << 1] = []; //! une taille est un nombre ou une constante ; donnez un nom à ce calcul : let TAILLE = ...;
}
method main() { }
