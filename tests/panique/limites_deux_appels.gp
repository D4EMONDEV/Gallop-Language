// Une même méthode, appelée avec de petits nombres puis avec un grand.
method(int) trois(n: int) { return n * 3; } //! limites_deux_appels.gp:2:36 4000000000000000000 * 3 est trop grand pour un « int ».
method main() {
    var s = 0;
    for (let i in 1..10) { s += trois(i); }
    println(s);
    println(trois(4_000_000_000_000_000_000));
}
