method(int) compte(n: int) {
    let suite = [n, n + 1];
    return compte(suite[1]) + suite.length; //! pile_directe.gp:3:12 « compte » s'appelle elle-même trop de fois : il n'y a plus de place pour un appel de plus.
}
method main() {
    println(compte(0));
}
