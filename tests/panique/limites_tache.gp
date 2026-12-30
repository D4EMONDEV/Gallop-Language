// Une tâche reçoit un nombre que personne d'autre ne donne.
method(int) cube(n: int) { return n * n * n; } //! limites_tache.gp:2:35 4398046511104 * 2097152 est trop grand pour un « int ».
method main() {
    println(cube(12));
    let t = start(() => cube(2_097_151));
    println(t.wait());
    let u = start(() => cube(2_097_152));
    println(u.wait());
}
