// Appelée par son nom, puis comme une valeur : on ne sait plus ce qu'elle reçoit.
method(int) carre(n: int) { return n * n; } //! limites_par_valeur.gp:2:36 5000000000 * 5000000000 est trop grand pour un « int ».
method(int) lance(f: (int) => int, n: int) { return f(n); }
method main() {
    println(carre(9));
    let f = carre;
    println(lance(f, 3_000_000_000));
    println([1, 2, 5_000_000_000].map(carre));
}
