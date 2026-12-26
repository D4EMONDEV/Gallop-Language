//! taches_faute.gp:5 : indice 5 hors limites (longueur 1)
// Une faute dans une tâche arrête tout le programme.
method main() {
    let t = [1];
    let u = start(() => t[5]);
    sleep(60);
    println(u.wait());
}
