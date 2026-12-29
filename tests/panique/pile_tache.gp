method(int) somme(n: int) { return somme(n + 1) + n; } //! pile_tache.gp:1:36 « somme » s'appelle elle-même trop de fois : il n'y a plus de place pour un appel de plus.
method main() {
    let t = start(() => somme(3));
    println(t.wait());
}
