// Une multiplication qui dépasse ce que contient un int, au fond de plusieurs appels.
method(int) factorielle(n: int) {
    return if (n <= 1) 1 else n * factorielle(n - 1); //! trop_grand.gp:3:31 21 * 2432902008176640000 est trop grand pour un « int ».
}
method main() {
    println(factorielle(20));
    println(factorielle(25));
}
